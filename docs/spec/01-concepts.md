# Concepts

Everything the other files assume you know. Each part builds on the one before.

## PART 1: what nginx does

A **web server** waits for programs (browsers, `curl`) to connect, reads a request such as
"give me `/index.html`", and sends back a response. nginx does three jobs:

| Job | Meaning |
|-----|---------|
| Static file server | The answer is a file on disk |
| Reverse proxy | The answer comes from another server (the **upstream**); nginx passes messages between them |
| Load balancer | A reverse proxy with several upstreams, choosing one per request |

nginx is known for handling very many connections with few processes. Most of this
project is about understanding how (PART 4).

## PART 2: talking over the network

**TCP** is the part of the operating system (OS) that carries bytes reliably and in order
between two programs. A program uses it through a **socket**, an object you read bytes from
and write bytes to. On Linux a socket is identified by a small integer, a **file descriptor (fd)**.

A server makes these calls in order:

| Call | What it does |
|------|--------------|
| `socket` | Creates a socket |
| `bind` | Attaches it to an address and port. `127.0.0.1` accepts only clients on the same machine, `0.0.0.0` accepts clients from any network |
| `listen` | Starts accepting. The OS keeps a queue of new clients; its maximum length is the **backlog** |
| `accept` | Takes one client off the queue and returns a **new** socket for that client |
| `read` / `write` | Receives / sends bytes |
| `close` | Ends the connection and frees the fd |

So there are two kinds of socket: one **listening** socket, which only produces clients, and one
**connection** socket per client.

Four facts cause most beginner bugs:

1. **TCP is a stream, not messages.** The client may send `GET / HTTP/1.1` and you may
   read `GE`, then `T / HT`, then the rest. Or two requests may arrive in one read. Never
   assume that one read is one request.
2. **`write` may write less than you asked.** It returns how many bytes it took. You must
   remember the rest and send it later.
3. **`read` returning 0 means the other side has finished sending** (end of file, EOF). It is
   not an error and does not mean "try again".
4. **Closing a socket that still has unread bytes sends a reset (RST)** instead of a normal
   goodbye. The client may then lose a response you already wrote. C2-R9 deals with this.

## PART 3: HTTP/1.1

**HTTP** is a text format sent over TCP. A request:

```
GET /sub/page.html?x=1 HTTP/1.1\r\n      request line: method, target, version
Host: example.com\r\n                    header: name, colon, value
Connection: keep-alive\r\n
\r\n                                     empty line: end of headers
                                         (optional body)
```

A response:

```
HTTP/1.1 200 OK\r\n                      status line: version, code, reason
Content-Type: text/html\r\n
Content-Length: 5\r\n
\r\n
hello                                    body
```

`\r\n` (carriage return + line feed, **CRLF**) ends each line.

| Term | Meaning |
|------|---------|
| **Target** | What is requested: a path plus an optional **query** after `?` |
| **Percent-encoding** | `%20` means the byte with hex value 20 (a space) |
| **Host header** | Which website is wanted. Many sites can share one IP address and port |
| **Keep-alive** | Reusing one connection for several requests. Default in 1.1, on request in 1.0 |
| **Pipelining** | Sending the next request before the previous response arrives. Responses must come back in order |
| **Hop-by-hop header** | A header about this one connection, such as `Connection`. A proxy must not forward it |

**How does the reader know where a body ends?** There are three ways:

| Method | Signal | Used when |
|--------|--------|-----------|
| `Content-Length: N` | Exactly N bytes follow | The size is known in advance |
| `Transfer-Encoding: chunked` | Pieces, each preceded by its size in hex; size 0 ends it | The size is not known in advance |
| Connection close | EOF | Responses only, mostly HTTP/1.0 |

If you get this wrong, you start reading the next request in the wrong place.

## PART 4: serving many clients at once

A normal (**blocking**) `read` pauses the thread until bytes arrive. With one
thread, one silent client freezes everybody. There are three solutions:

| Model | How | Cost |
|-------|-----|------|
| One thread per client | Each thread blocks on its own client | Memory and switching for every client, even idle ones |
| Language-managed threads | Goroutines, Java virtual threads. The code looks blocking | Cheap, but **the event loop is hidden from you** |
| **Event loop** (nginx) | One thread, sockets never block, the OS tells you which are ready | Cheap, but you track each client's progress yourself |

### How the event loop works

1. Set each socket to **non-blocking**. Now `read` with no data returns immediately with the
   result **would block** (`EAGAIN` / `EWOULDBLOCK`), meaning "not now, ask later".
2. Register each socket with the OS readiness service: `epoll` on Linux, `kqueue` on
   macOS/BSD. Say what you care about: readable, writable, or both. This is your **interest**.
3. Loop forever:

```
loop:
    timeout = time until the nearest timer expires
    events  = wait(timeout)          # the only place the program sleeps
    for each event:
        do as much work as possible without blocking, then stop
    run the expired timers
```

**The golden rule: nothing inside the loop may block.** One slow call delays every client.

### Level-triggered and edge-triggered

| Mode | You are told | Danger |
|------|--------------|--------|
| **Level** (epoll's default) | Repeatedly, as long as the socket is ready | Leaving write interest on with nothing to write makes the loop spin at 100% CPU |
| **Edge** (`EPOLLET`, used by nginx) | Once, when the socket becomes ready | If you stop reading before "would block", you may never be told again and the client hangs |

Two habits are correct in both modes: **read and write until "would block"**, and **ask for
write interest only while you have unsent bytes**. Start with level-triggered; it is more
forgiving. Switching to edge-triggered later is then one flag.

## PART 5: state machines

Because the loop leaves a client halfway through and returns later, each connection must
remember where it was. A **state machine** is that memory: a named state plus rules for
moving to the next one.

Example: recognising the method and the space after it, one byte at a time.

| State | Byte seen | Next state |
|-------|-----------|------------|
| `Start` | `A`-`Z` | `Method` |
| `Method` | `A`-`Z` | `Method` |
| `Method` | space | `BeforeTarget` |
| any | anything else | error 400 |

If the input stops after `GE`, the state stays `Method`. When `T ` arrives a second later, parsing
continues as if nothing had happened. You will use this idea three times: for the parser (C3),
for the connection (C2) and for chunked bodies (C11).

## PART 6: processes

A **process** is a running program with its own memory. nginx runs several:

| Process | Job |
|---------|-----|
| **Master** | Reads the config, opens listening sockets, starts and supervises workers. Never handles a client |
| **Worker** | Runs one event loop and serves clients. Usually one per CPU core |

**`fork`** copies the current process. The copy (the **child**) inherits open sockets, which is how
all workers can accept clients from the same port. A **signal** is a small notification sent to a
process, for example `kill -HUP <pid>`.

**Reload without downtime:** on `SIGHUP` the master checks the new config. If it is bad, it keeps
the old one running. If it is good, it starts new workers, then tells the old ones to finish
their current requests and exit. The listening socket stays open the whole time, so no client is
refused.

## Quick summary

| Question | Short answer |
|----------|--------------|
| Is one read one request? | No. It may be part of one, or several |
| What does `read` = 0 mean? | The other side finished sending |
| What is "would block"? | Not ready now; return to the loop and wait for an event |
| Where may the event loop sleep? | Only in the wait call |
| Why does a connection need a state? | The loop leaves and returns in the middle of the work |
| When do I ask for write events? | Only while there are unsent bytes |
| How does a reader know where a body ends? | Content-Length, chunked, or connection close |
| Why does a reload lose no clients? | The listening socket never closes, and old workers finish their requests |
