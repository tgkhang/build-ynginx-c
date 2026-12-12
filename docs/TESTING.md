# Testing

**Real nginx decides what is correct.** When you are unsure, ask it instead of guessing.

| # | Layer | Command | Where | Finds |
|---|-------|---------|-------|-------|
| 1 | Unit tests (C) | `make unit` | `tests/unit/test_*.c` | Logic mistakes in pure components |
| 2 | Integration tests (Python) | `make integration` | `tests/integration/test_*.py` | Socket, timing and wiring mistakes |
| 3 | Comparison with nginx | `bash scripts/compare.sh` | the bottom of that script | Any behaviour different from nginx |
| 4 | Load | `bash scripts/bench.sh` | | Leaks, lost connections, slowness |

`make test` runs 1 and 2 with the debug build, so memory errors stop the test and show the line.
`make check` is what CI runs.

## 1. Unit tests

Copy `tests/unit/test_example.c` to, for example, `tests/unit/test_http_parser.c`, and include your header.
The Makefile finds it automatically.

- **Table-driven:** one row per case and one loop. One more case is one more line.
- **Split test** for every incremental parser: cut each input at every position, feed both parts, expect
  the same result.
- **Exact-size buffers:** copy each input into a `malloc` of exactly its length before parsing. Then the sanitizer
  notices even one byte read too far. With a string literal it may not, because of the ending `\0`.
- **Every bug gets a test first.** Reproduce it, see the test fail, then fix it.

## 2. Integration tests

Python, so that the test code doesn't share mistakes with the server. `tests/integration/server.py` starts the
program on a free port and stops it afterwards:

```python
import unittest
from server import Server, read_all

class Basics(unittest.TestCase):
    def test_answers(self):
        with Server() as s, s.connect() as c:
            c.sendall(b"GET / HTTP/1.0\r\n\r\n")
            self.assertTrue(read_all(c).startswith(b"HTTP/1.1 200 "))
```

`c` is a plain TCP socket, so you control every byte and every pause: slow clients, half requests, pipelining.
If your server crashes, the test fails and the sanitizer report appears in the output.

`Server` uses the `--port` option from task T1.4, and works as soon as you have written it.

## 3. Comparison with real nginx

```sh
docker compose up -d --build nginx ynginx
docker compose run --rm dev bash scripts/compare.sh
```

It sends the same requests to both servers and compares the status, the important headers, and the body of
successful responses. Cases are grouped by step, so failures in later steps are normal. Add your own at the bottom
of the script:

```sh
http_case GET /some/path -H 'Host: a.test'
raw_case "name shown in the output" 'GET / HTTP/1.1\r\nBroken\r\n\r\n'
```

## 4. Load tests

```sh
docker compose run --rm dev bash scripts/bench.sh /hello.txt
docker compose run --rm -e CONNS=1000 -e DURATION=30s dev bash scripts/bench.sh
```

Correctness comes first: no socket errors that nginx does not also have, and memory and fd counts that stop growing.

**The numbers are only rough.** `www/` is a Windows folder shared with the container, which is slow, so even real nginx
reaches only about 1000 requests per second. A server that does not read files yet looks much faster than nginx; that
is not a real win. For real measurements use a Linux machine.
