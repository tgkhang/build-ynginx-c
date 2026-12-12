# Acceptance criteria

A step is done when **every** line of its table is true. Read the table before you start coding.

**How to verify:**

| Word in the table | Meaning |
|-------------------|---------|
| unit | A unit test next to the code |
| integration | A test that starts the real program and talks to it over TCP |
| compare | `bash scripts/compare.sh` against real nginx |
| load | `bash scripts/bench.sh` |
| manual | Run the command and look |

## Every step

| ID | Criterion | Verify |
|----|-----------|--------|
| AC-0.1 | All tests of this step and of earlier steps pass, with no sanitizer report | `make test` |
| AC-0.2 | The format is right, and there are no compiler warnings | `make fmt`, then `make check` |
| AC-0.3 | No input from a client can crash the server | Review: every length is checked before copying, every `malloc` result is checked |
| AC-0.4 | You can explain the new code without looking at it | Write 5 sentences in the commit message or your notes |

## v1

### Step 1: blocking server

| ID | Given / when | Then | Verify |
|----|--------------|------|--------|
| AC-1.1 | `curl -v` | Valid 200 response, body complete | integration |
| AC-1.2 | 100 requests, one after another | All succeed | integration |
| AC-1.3 | A client connects and leaves without sending | The next client is served | integration |
| AC-1.4 | The port is already in use | Clear message, exit code 1 | manual |

### Step 2: event loop

| ID | Given / when | Then | Verify |
|----|--------------|------|--------|
| AC-2.1 | One client is connected and silent | Other clients get answers at once | integration |
| AC-2.2 | 1000 clients at the same time | All get an answer | integration |
| AC-2.3 | A client sends its request one byte at a time | It gets a correct answer | integration |
| AC-2.4 | A client reads a 10 MB response slowly | It receives every byte, and others are not delayed | integration |
| AC-2.5 | The load has ended | `ls /proc/<pid>/fd \| wc -l` is back to its starting value | manual |
| AC-2.6 | No clients, or only idle ones | CPU use is about 0% | manual, `top` |
| AC-2.7 | 100 connections for 10 seconds | 0 socket errors | load |

AC-2.2 may need a higher fd limit: `ulimit -n 4096`.

### Step 3: request parser

| ID | Given / when | Then | Verify |
|----|--------------|------|--------|
| AC-3.1 | Every row C3-R1 to R7 and R9 to R29 | The stated result | unit |
| AC-3.2 | Each valid request cut in two at every position | Same result as whole | unit |
| AC-3.3 | Each valid request fed one byte at a time | Same result as whole | unit |
| AC-3.4 | Two requests in one buffer | `consumed` points exactly at the second | unit |
| AC-3.5 | 1 million random inputs | No crash | unit |
| AC-3.6 | An endless header line | Rejected at the limit; memory stays flat | integration |

### Step 4: static files

| ID | Given / when | Then | Verify |
|----|--------------|------|--------|
| AC-4.1 | Every row C4-R1 to R13 | The stated result | unit |
| AC-4.2 | Every row C5-R1 to R11 | The stated result | integration |
| AC-4.3 | `/../`, `/%2e%2e/`, `//etc/passwd` and similar | Nothing outside `root` is ever served | integration |
| AC-4.4 | `HEAD` for a file and for a missing file | Headers with the right length, no body | integration |
| AC-4.5 | A 100 MB file | Same checksum as on disk; memory stays flat | manual |
| AC-4.6 | The step 3 and step 4 cases | They match nginx, except for the `connection` header | compare |

### Step 5: keep-alive and timeouts

| ID | Given / when | Then | Verify |
|----|--------------|------|--------|
| AC-5.1 | Every row C2-R10 to R15 | Stays open or closes as stated | integration |
| AC-5.2 | Three pipelined requests in one write | Three responses in order | integration |
| AC-5.3 | An idle kept-alive connection | Closed after `keepalive_timeout`, nothing sent | integration |
| AC-5.4 | One header byte per second | Closed at `client_header_timeout` in total | integration |
| AC-5.5 | A POST with a 5-byte body, then a GET | The body is never treated as a request | integration |
| AC-5.6 | All cases up to step 5 | They match nginx | compare |
| AC-5.7 | 100 connections for 10 seconds | 0 socket errors, and clearly faster than step 4 | load |

### Step 6: config file

| ID | Given / when | Then | Verify |
|----|--------------|------|--------|
| AC-6.1 | Every row C7-R1 to R8 | The stated result | unit |
| AC-6.2 | Every row C7-R9 to R21 and R23 | Exact message and line number | unit |
| AC-6.3 | `ynginx -t -c conf/ynginx.conf` | Both success lines, exit code 0 | integration |
| AC-6.4 | A broken file | The error, exit code 1, no port opened | integration |
| AC-6.5 | Change `root`, `listen` or a timeout in the file | The behaviour changes without recompiling | integration |
| AC-6.6 | Search the code for fixed ports, paths and timeouts | Only the defaults remain, in one place | manual |

### Step 7: virtual hosts and locations

| ID | Given / when | Then | Verify |
|----|--------------|------|--------|
| AC-7.1 | Every row C8-R1 to R3 and R5 to R7 | The stated result | unit |
| AC-7.2 | The worked example in C8 | Every row (without regex, `/documents/1.jpg` gives C) | unit |
| AC-7.3 | The locations in a different file order | The same results | unit |
| AC-7.4 | Two sites on one port | `Host` decides; an unknown host gets the default | integration |
| AC-7.5 | New cases with different `Host` headers | They match nginx | compare |

## v2

### Step 8: processes and signals

| ID | Given / when | Then | Verify |
|----|--------------|------|--------|
| AC-8.1 | `worker_processes 2` | One master and two workers | integration |
| AC-8.2 | `kill -9` one worker | A new one appears within a second | integration |
| AC-8.3 | `-s reload` during load | 0 errors | load |
| AC-8.4 | `-s reload` with a broken config | The error is logged, the old config keeps serving | integration |
| AC-8.5 | `-s quit` during a slow download | The download completes, then all processes are gone | integration |
| AC-8.6 | `-s stop` | All processes gone within a second, pid file removed | integration |
| AC-8.7 | 20 reloads in a row | No zombies, no fd growth in the master | manual |

### Step 9: efficient output

| ID | Given / when | Then | Verify |
|----|--------------|------|--------|
| AC-9.1 | Writes stopped at every possible byte | The output is identical | unit |
| AC-9.2 | A 100 MB download | Same checksum | integration |
| AC-9.3 | `strace -c` during file downloads | `sendfile` is used instead of `read` + `write` | manual |
| AC-9.4 | Results before and after | Recorded in the commit | load |

### Step 10: logs

| ID | Given / when | Then | Verify |
|----|--------------|------|--------|
| AC-10.1 | The same request to both servers | Lines are equal, except for time and client address | manual |
| AC-10.2 | Quotes and line breaks in `User-Agent` and the target | Still exactly one safe log line | unit |
| AC-10.3 | Each request under load | Exactly one line; nothing is lost after `-s quit` | load |

### Step 11: request bodies

| ID | Given / when | Then | Verify |
|----|--------------|------|--------|
| AC-11.1 | Valid and invalid chunked bodies, also cut at every byte | The correct result | unit |
| AC-11.2 | A body above the limit, with a length and chunked | 413, and the client really receives it | integration |
| AC-11.3 | The POST plus GET pipeline from C11-R4 | 405, then 200 | integration |
| AC-11.4 | A huge chunk size such as `FFFFFFFFFFFFFFFFF` | 400 or 413, no overflow, no large allocation | unit |

### Step 12: reverse proxy

| ID | Given / when | Then | Verify |
|----|--------------|------|--------|
| AC-12.1 | Every row C12-R1 to R12 | The stated result | unit, integration |
| AC-12.2 | The backend is down | 502 | compare |
| AC-12.3 | The backend never answers | 504 after `proxy_read_timeout`; other clients are not delayed | integration |
| AC-12.4 | A fast backend, a slow client, a 100 MB response | Memory stays flat, the checksum matches | integration |
| AC-12.5 | Client or backend disconnects in each state | No crash; the fd count returns to its starting value | integration |
| AC-12.6 | Proxy cases | They match nginx | compare |

### Step 13: load balancing

| ID | Given / when | Then | Verify |
|----|--------------|------|--------|
| AC-13.1 | Weights 5:1:1, 14 requests | `aabacaa` twice | unit |
| AC-13.2 | One of three backends stops during a GET load | Clients see 0 errors | load |
| AC-13.3 | That backend returns | It gets requests again after `fail_timeout` | unit, with made-up times |
| AC-13.4 | All backends are down | 502, quickly | integration |
| AC-13.5 | A POST fails after it was sent | It is not sent again | integration |
