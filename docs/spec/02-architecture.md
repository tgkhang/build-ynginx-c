# Architecture

## PART 1: the components

Each component has one job. "Pure" means it only turns input into output, with no sockets or
files, so you can unit-test it without starting a server.

| ID | Component | Job in one sentence | Pure? | Step |
|----|-----------|---------------------|-------|------|
| [C1](components/C01-event-loop.md) | Event loop and timers | Says which connection can make progress now | no | 2, 5 |
| [C2](components/C02-connection.md) | Connection | Remembers one client's state and buffers | no | 1, 2, 5, 9 |
| [C3](components/C03-request-parser.md) | Request parser | Turns bytes into a request | **yes** | 3 |
| [C4](components/C04-uri.md) | URI normalizer | Turns a raw target into a safe path | **yes** | 4 |
| [C5](components/C05-static-files.md) | Static file handler | Turns a path into a file, redirect or error | no | 4 |
| [C6](components/C06-response.md) | Response writer | Turns a result into response bytes | **yes** | 4, 9 |
| [C7](components/C07-config.md) | Configuration | Turns a config file into typed settings | **yes** | 6 |
| [C8](components/C08-router.md) | Router | Chooses the server block and the location | **yes** | 7 |
| [C9](components/C09-processes.md) | Process manager | Runs master, workers and signals | no | 8 |
| [C10](components/C10-logging.md) | Logging | Writes access and error logs | no | 10 |
| [C11](components/C11-request-body.md) | Request body reader | Finds where a request body ends | **yes** | 11 |
| [C12](components/C12-proxy.md) | Reverse proxy | Gets the response from an upstream | no | 12 |
| [C13](components/C13-load-balancer.md) | Load balancer | Chooses which upstream to use | **yes** | 13 |

More than half are pure. Keep them that way: those are the parts you can get fully right
with fast, simple tests.

## PART 2: the life of a request

```
 client
   | bytes
   v
[C1 event loop] --"fd 7 is readable"--> [C2 connection] read until would-block
                                             |
                                             v
                                        [C3 parser] --incomplete--> back to C1
                                             |      \-----error---> C6 (400, 414, 505...)
                                             | request
                                             v
                                        [C4 normalize URI] --bad--> C6 (400)
                                             | path
                                             v
                                        [C8 router] which server? which location?
                                             |
                        +--------------------+--------------------+
                        v                                         v
                 [C5 static files]                  [C11 body] -> [C13 choose] -> [C12 proxy]
                        |                                         |
                        +--------------------+--------------------+
                                             v
                                        [C6 response] -> [C2 connection] write until would-block
                                             |
                                             v
                                        [C10 access log]
                                             |
                             keep-alive? --yes--> parse leftover bytes, then wait in C1
                                        \--no---> close
```

Before step 7 there is no router: every request goes to the static handler with one fixed root.

## PART 3: connection states

This table is the heart of the server. Draw it yourself as a diagram before step 2.

| State | Waiting for | Timer | Leaves when | Goes to |
|-------|-------------|-------|-------------|---------|
| `ReadingHeaders` | readable | `client_header_timeout` | Headers complete | `ReadingBody` or `Handling` |
| | | | Parse error | `Writing`, then close |
| | | | Timer or EOF | `Closed`, no response |
| `ReadingBody` (step 11) | readable | `client_body_timeout` | Body complete | `Handling` |
| `Handling` | nothing, or the upstream (step 12) | proxy timeouts | Response ready | `Writing` |
| `Writing` | writable, only if the last write was partial | `send_timeout` | All sent, keep-alive | `Idle` |
| | | | All sent, not keep-alive | `Closed` |
| `Idle` | readable | `keepalive_timeout` | First byte of the next request | `ReadingHeaders` |
| | | | Timer or EOF | `Closed` |
| `Closed` | nothing | none | fd closed, timer removed, table entry freed | |

When `Writing` finishes, **check the read buffer before waiting.** With pipelining, the next
request may already be there, and no new event will come for it.

## PART 4: who may know about whom

| Rule | Reason |
|------|--------|
| C3, C4, C6, C7, C8, C11 and C13 never touch a socket | They stay testable |
| Only C1 waits; nothing else sleeps or blocks | The golden rule |
| Only C2 reads and writes client sockets | Partial reads and writes are handled in one place |
| C5 and C12 return a result; they don't write to the client | Errors can still become a clean 404 or 502 |
| Config is read-only after startup | Nothing to lock, and a reload simply builds a new one |

Reading a file from disk can block too. nginx accepts this by default, and so can you. Read large
files in pieces, so that one download does not delay everyone else.

## PART 5: source layout

Everything is flat in `src/`. Each component is one `.c` file plus one `.h` file that declares
only what other components may use. Anything else is `static`, which means private to its file.

| Component | Files in `src/` | nginx reference |
|-----------|-----------------|-----------------|
| C1 | `event_loop.c`, `timer.c` | `src/event/ngx_event.c`, `src/event/modules/ngx_epoll_module.c`, `ngx_event_timer.c` |
| C2 | `connection.c`, `buffer.c` | `src/core/ngx_connection.c`, `ngx_buf.c` |
| C3 | `http_parser.c` | `src/http/ngx_http_parse.c` |
| C4 | `uri.c` | `ngx_http_parse_complex_uri` in `src/http/ngx_http_parse.c` |
| C5 | `static_file.c` | `ngx_http_static_module.c`, `ngx_http_index_module.c` |
| C6 | `response.c` | `ngx_http_header_filter_module.c`, `ngx_http_special_response.c` |
| C7 | `conf_token.c`, `conf_parse.c`, `config.c` | `src/core/ngx_conf_file.c` |
| C8 | `router.c` | `ngx_http_core_module.c` |
| C9 | `process.c` | `src/os/unix/ngx_process_cycle.c` |
| C10 | `log.c`, `access_log.c` | `ngx_http_log_module.c` |
| C11 | `body.c` | `ngx_http_request_body.c` |
| C12, C13 | `proxy.c`, `balancer.c` | `ngx_http_upstream.c`, `ngx_http_upstream_round_robin.c` |

Create each file when you reach its step. The Makefile compiles every `.c` file in `src/` by itself.
`main.c` should stay small: unit tests are linked with everything except `main.c`.

## Quick summary

| Question | Short answer |
|----------|--------------|
| Which component waits? | Only C1 |
| Which component touches client sockets? | Only C2 |
| Who chooses the status code? | The component that finds the problem; C6 only formats it |
| What happens after a response is sent? | Check for leftover bytes, then go idle or close |
| Why keep so many parts pure? | They can be tested without a network |
