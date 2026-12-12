# Step by step

Do the tasks in order. Every task ends with a **Check**: run it before moving on.
Finish a step by passing its criteria in [04-acceptance.md](04-acceptance.md).

The nginx source files to read for each step are in [NGINX-SOURCE.md](../NGINX-SOURCE.md). What C
you need before each step is in the [toolbox](toolbox.md#part-2-c-to-know-before-each-step).

| Step | You build | Components | Size |
|------|-----------|------------|------|
| 0 | The environment | | small |
| 1 | Blocking server | C2 | small |
| 2 | Event loop | C1, C2 | **large** |
| 3 | Request parser | C3 | **large** |
| 4 | Static files | C4, C5, C6 | medium |
| 5 | Keep-alive and timeouts | C1, C2 | medium |
| 6 | Config file | C7 | medium |
| 7 | Virtual hosts and locations | C8 | small |
| | **v1 is complete** | | |
| 8 | Processes and signals | C9 | **large** |
| 9 | Efficient output | C2, C6 | medium |
| 10 | Logs | C10 | small |
| 11 | Request bodies | C11 | medium |
| 12 | Reverse proxy | C12 | **large** |
| 13 | Load balancing | C13 | medium |

---

# v1: simple nginx

## Step 0: environment

| Task | Do | Check |
|------|----|-------|
| T0.1 | Start the real nginx: `docker compose up -d nginx` | `curl -i http://localhost:8081/` shows the test page |
| T0.2 | Run the tests in the Linux container: `docker compose run --rm dev make test` | They pass |
| T0.3 | Talk to nginx by hand, without curl: in the `dev` shell run `printf 'GET /hello.txt HTTP/1.0\r\n\r\n' \| nc nginx 8080` | You see the status line, headers and body. Name every part |

## Step 1: blocking server

**Why:** learn the socket calls with nothing else in the way.

| Task | Do | Check |
|------|----|-------|
| T1.1 | Listen on `0.0.0.0:8080`, accept one client, print what it sends, exit | `curl localhost:8080` makes your program print a request |
| T1.2 | Send a fixed 200 response with a correct `Content-Length`, then close | `curl -v` shows your response without warnings |
| T1.3 | Put it in an endless loop. An error from one client must not end the loop | Run curl 5 times |
| T1.4 | Add a temporary `--port N` option for tests (removed in step 6). Accept `-c FILE` and ignore it for now, because the Docker image passes it | Two copies run on two ports |
| T1.5 | Read `tests/integration/server.py`, which starts your program on a free port. Write your first test with it | `make test` passes |
| T1.6 | See the problem for yourself: open `nc localhost 8080` and type nothing, then run curl in another window | curl hangs. This is why step 2 exists |

> **Trap:** with `127.0.0.1` instead of `0.0.0.0`, the server cannot be reached from outside its
> Docker container.

## Step 2: event loop

**Why:** this is what makes nginx nginx. Read [C1](components/C01-event-loop.md) and
[C2](components/C02-connection.md#reading-and-writing), and draw the state diagram first.

| Task | Do | Check |
|------|----|-------|
| T2.1 | Register a non-blocking listening socket with the poller. On an event, accept until would-block, print, close | Each curl prints one line. The CPU is idle in between |
| T2.2 | Keep accepted connections in a table, register them, print the bytes they send | Two `nc` windows can send text in turns |
| T2.3 | Add the states `ReadingHeaders`, `Writing`, `Closed`. For now, a request ends at the first empty line | curl gets a response |
| T2.4 | Handle partial writes. Test with a fixed 10 MB response and a client that reads slowly | `curl --limit-rate 1M` receives every byte |
| T2.5 | Write one `close` function and use it everywhere (C1-R5) | The fd count returns to its starting value |
| T2.6 | Load test | `bench.sh` reports 0 socket errors |

## Step 3: request parser

**Why:** real clients send incomplete, strange and hostile input. Read
[C3](components/C03-request-parser.md).

| Task | Do | Check |
|------|----|-------|
| T3.1 | Write the test table first, from the rules in C3: input, expected result | The tests compile and fail |
| T3.2 | Parse the request line | R1-R7 and R9-R12 pass |
| T3.3 | Parse headers until the empty line, and return `consumed` | R13-R19 pass |
| T3.4 | Check the meaning: `Host`, `Content-Length`, `Transfer-Encoding` | R20-R26 pass |
| T3.5 | Add the size limits | R27-R29 pass |
| T3.6 | Add the split test and the one-byte test | They pass for every valid request in the table |
| T3.7 | Replace the "first empty line" check in the connection with the parser. Send a minimal error response for errors | `printf 'get / HTTP/1.1\r\n\r\n' \| nc ...` gets 400 |

Write T3.1 to T3.6 as a pure module with no socket. Only T3.7 touches the server.

## Step 4: static files

**Why:** the first version that does something useful. Read [C4](components/C04-uri.md),
[C5](components/C05-static-files.md) and [C6](components/C06-response.md).

| Task | Do | Check |
|------|----|-------|
| T4.1 | Response writer: status line, standard headers, error pages | The 404 page is exactly 146 bytes |
| T4.2 | URI normalizer, with a test table from C4 | R1-R13 pass |
| T4.3 | Serve a file: join with root, open, size, type. Use root `/usr/share/ynginx/www`, plus a temporary `--root DIR` option for tests | `curl localhost:8080/hello.txt` |
| T4.4 | Folders: index file, 301, 403 | `/`, `/sub` and `/sub/` behave as in C5 |
| T4.5 | Methods: HEAD, 405, and the order of the decision table | C5-R1 and C5-R7 pass |
| T4.6 | Send large files in pieces | A 1 GB download does not raise memory use |
| T4.7 | `Last-Modified` and 304 | Two curls, the second with `If-Modified-Since` |
| T4.8 | Run `compare.sh` | The step 3 cases pass. In the step 4 cases, the only difference left is the `connection` line |

Keep answering `Connection: close` and closing until step 5. Until then nearly every step 4 comparison
is reported as `FAIL`, because nginx answers `keep-alive`. That is expected; look at the other lines.

## Step 5: keep-alive and timeouts

**Why:** opening a connection for each file is slow, and connections that never close use up the
server. Read [C2, keep-alive](components/C02-connection.md#keep-alive-step-5) and
[C1, timers](components/C01-event-loop.md#timers).

| Task | Do | Check |
|------|----|-------|
| T5.1 | Decide keep-alive from version, header and status, as a pure function | Table test for C2-R10 to R15 |
| T5.2 | After a response, reset the request state and go to `Idle` | curl with two URLs prints "Re-using existing connection" |
| T5.3 | Pipelining: after writing, try the leftover bytes first | Two requests in one `printf` get two responses |
| T5.4 | Timer structure (see [C1](components/C01-event-loop.md#timers)): set, cancel, remove expired, nearest deadline | Unit tests with made-up times |
| T5.5 | Use the nearest deadline as the wait timeout; close expired connections | An idle `nc` is closed after the timeout |
| T5.6 | Connect the three timeouts in C2-R17 to R19. Make them configurable for tests | The slowloris test passes |
| T5.7 | A request with a `Content-Length` body: discard those bytes, or close | Body bytes are never parsed as a request |

## Step 6: config file

**Why:** the settings leave the code. Read [C7](components/C07-config.md).

| Task | Do | Check |
|------|----|-------|
| T6.1 | Tokenizer with line numbers | R1-R5 pass |
| T6.2 | Parser to a generic tree. No directive names in this code | Printing the tree of `conf/ynginx.conf` looks right |
| T6.3 | Structure errors | R9-R13, R20 and R21 pass |
| T6.4 | Builder with a directive table (name, contexts, argument count), as nginx does | R14-R19 and R23 pass |
| T6.5 | Inheritance `http` → `server` | R6-R8 pass |
| T6.6 | `-c` and `-t`. Remove `--port` and `--root`, and let `server.py` write a config file | R24-R26 pass; every older test still passes |

For now accept `location / { }` and ignore what it says. Step 7 gives it meaning.

## Step 7: virtual hosts and locations

**Why:** one server, many sites, different rules per path. Read [C8](components/C08-router.md).

| Task | Do | Check |
|------|----|-------|
| T7.1 | Choose the server block, as a pure function of port, host and config | Table test for R1-R3 and R5-R6 |
| T7.2 | Several listening sockets in one event loop | Two ports answer |
| T7.3 | Choose the location: exact, prefix, `^~` | The worked example in C8 |
| T7.4 | Settings inherit into locations; duplicate locations are an error | C7-R6 for locations, C7-R22 and C8-R7 |
| T7.5 | Add a second server to **both** config files, and new cases to `compare.sh` | All cases pass |
| T7.6 | *Optional:* regex locations, wildcard names | The complete worked example |

**This is v1.** Tag it `v1.0`, write down what was hard, and take a break before step 8.

---

# v2: the real nginx shape

## Step 8: processes and signals (Linux only)

Read [C9](components/C09-processes.md). Work inside the `dev` container.

| Task | Do | Check |
|------|----|-------|
| T8.1 | Fork one worker that runs your event loop; the master waits | `ps` shows two processes, and curl works |
| T8.2 | Several workers sharing the listening socket | Print the pid per request: different workers answer |
| T8.3 | Signal handling through a pipe in the event loop. `SIGTERM` stops everything | No process is left over |
| T8.4 | Start a new worker when one dies | `kill -9` a worker; a new one appears |
| T8.5 | Graceful quit | A slow download finishes after `SIGQUIT` |
| T8.6 | Pid file and `-s stop\|quit\|reload` | All three commands work |
| T8.7 | Reload | No errors while `bench.sh` runs; a broken config keeps the old one running |

## Step 9: efficient output

Read [C6, efficient output](components/C06-response.md#efficient-output-step-9). Save `bench.sh` results **before** you start.

| Task | Do | Check |
|------|----|-------|
| T9.1 | Make the output queue a list of memory and file pieces | All old tests pass |
| T9.2 | Unit-test resuming after a partial write, stopping at every byte | No byte is lost or repeated |
| T9.3 | `writev` for headers plus small bodies | `strace` shows one call per small response |
| T9.4 | `sendfile` for files | `strace` shows `sendfile`; the checksum of a 100 MB file matches |
| T9.5 | Measure again | Both results are in the commit message |

## Step 10: logs

Read [C10](components/C10-logging.md).

| Task | Do | Check |
|------|----|-------|
| T10.1 | Format function for one access line, with escaping | Table test for R1-R5 |
| T10.2 | Buffered writing, with a timer and on exit | `strace` shows far fewer writes than requests |
| T10.3 | Error log with levels. Replace your debug prints | `error_log ... warn` hides `info` |

## Step 11: request bodies

Read [C11](components/C11-request-body.md).

| Task | Do | Check |
|------|----|-------|
| T11.1 | `Content-Length` bodies, across several reads | Split test |
| T11.2 | Chunked decoder | Table test and split test |
| T11.3 | Size limit, 413, lingering close (C2-R9) | curl shows the 413, not "connection reset" |
| T11.4 | Discard bodies nobody needs | The POST plus GET pipeline in R4 |
| T11.5 | `Expect: 100-continue` | A large curl upload starts without a pause |

## Step 12: reverse proxy

Read [C12](components/C12-proxy.md). First add a backend such as `traefik/whoami` to
`docker-compose.yml`, and `proxy_pass` to both config files.

| Task | Do | Check |
|------|----|-------|
| T12.1 | Build the upstream request: path and headers, as a pure function | Table test for R1-R8 |
| T12.2 | Response head parser, reusing the ideas from C3 | Split test |
| T12.3 | Non-blocking connect, send, read headers, for small responses with `Content-Length` | curl through the proxy works |
| T12.4 | Stream the body with a limited buffer | A slow client does not raise memory use |
| T12.5 | Chunked and close-delimited upstream responses | R11, for HTTP/1.1 and 1.0 clients |
| T12.6 | Failures and timeouts | R14-R18 |
| T12.7 | Look for fd leaks: break the client and the upstream at each state | The fd count returns to its starting value |

## Step 13: load balancing

Read [C13](components/C13-load-balancer.md).

| Task | Do | Check |
|------|----|-------|
| T13.1 | Weighted round-robin as a pure function | `a a b a c a a` |
| T13.2 | `upstream` block in the config | Requests are spread over three backends |
| T13.3 | `max_fails`, `fail_timeout`, trying the next peer | Stop one backend: clients see no errors |
| T13.4 | `least_conn` | One slow backend gets fewer requests |
| T13.5 | Reuse upstream connections | `strace` shows fewer `connect` calls |

For gzip, TLS and more, see [extras](../NGINX-SOURCE.md#extras).
