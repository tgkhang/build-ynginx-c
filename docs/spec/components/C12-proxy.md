# C12: reverse proxy

**Step:** 12 · **Needs:** C1, C3 (the same parsing ideas), C6, C11

## Job

Send the client's request to an upstream server and stream the response back, **in the same event
loop**. One request now has two sockets. Both are registered, and either can be ready first.

## Upstream states

| State | Waiting for | Timer | On failure |
|-------|-------------|-------|------------|
| `Connecting` | upstream writable | `proxy_connect_timeout` | 502, or 504 on timeout |
| `SendingRequest` | upstream writable | `proxy_send_timeout` | 502, or 504 on timeout |
| `ReadingHeaders` | upstream readable | `proxy_read_timeout` | 502, or 504 on timeout |
| `Streaming` | upstream readable, or client writable | `proxy_read_timeout` | Too late for a 502: close the client |

Each timer runs between two successful operations, not over the whole transfer.

A non-blocking connect returns immediately with "in progress". Later the socket becomes writable,
**both on success and on failure**. Ask the socket for its error (`SO_ERROR`) to find out which.

## Which path is sent

| ID | Config | Request | Upstream receives (observed) |
|----|--------|---------|------------------------------|
| C12-R1 | `location /p1/ { proxy_pass http://u; }` | `/p1/a%20b/../c?q=1` | `/p1/a%20b/../c?q=1`: the **raw** target, unchanged |
| C12-R2 | `location /p2/ { proxy_pass http://u/; }` | `/p2/a%20b?q=1` | `/a%20b?q=1` |
| C12-R3 | `location /p3 { proxy_pass http://u/x; }` | `/p3/y` | `/x/y` |
| C12-R4 | `location /p1/` with `proxy_pass` | `/p1` | Nothing: the client gets a 301 to `/p1/` |

If `proxy_pass` has a path, even just `/`, the matched location prefix is replaced by it, using the
normalized path, percent-encoded again. If it has none, nothing changes. This one slash is a famous
source of nginx mistakes.

## Request headers

| ID | Rule |
|----|------|
| C12-R5 | `Host` becomes the host and port from `proxy_pass` (observed). |
| C12-R6 | Drop `Connection`, `Keep-Alive`, `Upgrade`, `TE`, `Transfer-Encoding` and `Expect`. Forward everything else unchanged. |
| C12-R7 | Read the whole request body first, then send it with `Content-Length`, even if it arrived chunked (observed). |
| C12-R8 | Send `HTTP/1.1`. Add `Connection: close` until step 13 adds connection reuse. |

`X-Forwarded-For` is not added automatically (observed).

> Older articles say that nginx uses HTTP/1.0 for upstreams. Version 1.30.6 sends HTTP/1.1 by
> default (observed).

## Response

| ID | Rule |
|----|------|
| C12-R9 | Replace the upstream's `Server` and `Date` with your own. Drop its `Connection` and `Keep-Alive`. Forward the rest (observed). |
| C12-R10 | The upstream sent `Content-Length`: forward it and the bytes (observed). |
| C12-R11 | The upstream sent chunked, or ends its body by closing: send chunked to an HTTP/1.1 client (observed). To an HTTP/1.0 client, send plain bytes and close at the end (observed). |
| C12-R12 | There is no body after a `HEAD` request or in a 204 or 304 response, whatever the headers say. |
| C12-R13 | **Backpressure:** limit the bytes buffered per request, for example to 64 KB. When full, stop reading from the upstream until the client has taken some. Without this, a fast upstream and a slow client fill your memory. |

## Failures

| ID | Situation | Result |
|----|-----------|--------|
| C12-R14 | Connection refused (observed), or closed before the headers are complete | 502 |
| C12-R15 | Timeout before the headers are complete | 504 (observed) |
| C12-R16 | The response is not HTTP | 502. **Deviation:** nginx did not answer 502 here; it passes the bytes through |
| C12-R17 | The upstream fails after you sent the status line | Close the client connection, so that it sees an incomplete response |
| C12-R18 | The client leaves early | Close the upstream connection too |
| C12-R19 | The upstream host name does not exist | Config error at startup: `host not found in upstream "x"` (observed) |

For R19, resolve names once, at startup. DNS lookups block, so they must never happen in the loop.

After any ending, both sockets and both timers must be gone. fd leaks are the typical bug here.
