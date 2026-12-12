# C3: request parser

**Step:** 3 · **Pure** · **Read first:** [concepts, PART 3](../01-concepts.md#part-3-http11) and [PART 5](../01-concepts.md#part-5-state-machines)

## Job

Turn bytes into a request: method, raw target, version, headers. It works incrementally: give
it whatever has arrived, and it continues from where it stopped.

## Interface

```
feed(bytes) -> Incomplete                     need more bytes
             | Complete(request, consumed)    consumed = bytes used; the rest is the body or next request
             | Error(status)                  answer with this status, then close
```

`consumed` matters: without it, pipelining cannot work.

## Request line

| ID | Input | Result (observed, except R12) |
|----|-------|-------------------------------|
| C3-R1 | `GET / HTTP/1.1` | Accepted |
| C3-R2 | Method with characters outside `A`-`Z`, `_` and `-`, such as `get` | 400 |
| C3-R3 | Unknown but well-formed method, `FOO` | The parser accepts it; the static handler answers 405 |
| C3-R4 | Empty lines before the request line | Skipped |
| C3-R5 | Several spaces between the parts | Accepted |
| C3-R6 | A space inside the target, `GET /a b.txt HTTP/1.1` | 400 |
| C3-R7 | Target not starting with `/`, such as `hello.txt` or `*` | 400 |
| C3-R8 | Absolute target, `GET http://host/hello.txt HTTP/1.1` | Accepted, the path is `/hello.txt`. You may add this one later |
| C3-R9 | `HTTP/1.0`, `HTTP/1.1`, also `HTTP/1.2` | Accepted. The response always says `HTTP/1.1` |
| C3-R10 | `HTTP/2.0`, `HTTP/3.0` | 505 |
| C3-R11 | `HTTP/1`, `HTTX/1.1` | 400 |
| C3-R12 | No version, `GET /` (this is HTTP/0.9) | 400. **Deviation:** nginx sends the bare body without headers |

## Headers

| ID | Input | Result |
|----|-------|--------|
| C3-R13 | Name letter case | Ignored when comparing: `host` = `Host` |
| C3-R14 | Spaces around the value | Removed |
| C3-R15 | Lines ending in `\n` without `\r` | Accepted (observed) |
| C3-R16 | Line without a colon | That line is ignored, the request continues (observed) |
| C3-R17 | Space before the colon, `Foo : b` | 400 (observed) |
| C3-R18 | Line starting with a space | 400 (observed) |
| C3-R19 | A zero byte in a header | 400 (observed) |
| C3-R20 | HTTP/1.1 with a missing or empty `Host` | 400 (observed) |
| C3-R21 | HTTP/1.0 without `Host` | Accepted (observed) |
| C3-R22 | Two `Host` headers, or an invalid one such as `a/b` | 400 (observed) |
| C3-R23 | `Content-Length` that is negative, not a number, or repeated | 400 (observed) |
| C3-R24 | Both `Content-Length` and `Transfer-Encoding` | 400 (observed) |
| C3-R25 | `Transfer-Encoding` other than `chunked` | 501 (observed) |
| C3-R26 | `Transfer-Encoding` in HTTP/1.0 | 400 (observed) |

R23, R24 and R26 prevent **request smuggling**: if two servers disagree about where a body ends,
an attacker can hide a second request inside the first.

## Limits

| ID | Situation | Result |
|----|-----------|--------|
| C3-R27 | Request line longer than 8 KB | 414 (observed with 9 KB) |
| C3-R28 | One header line longer than 8 KB | 400 (observed with 9 KB) |
| C3-R29 | All headers together above 32 KB | 400 (observed with 35 KB) |

These come from nginx's default setting `large_client_header_buffers 4 8k`. Check the limit **while**
reading, not after, or a client can fill your memory with one endless line.

## Design notes

- Process one byte at a time with an explicit state. Searching the buffer for `\r\n\r\n` and then
  splitting strings looks easier, but it re-scans the buffer after each read and makes the cases
  above hard to get right.
- Work on **bytes**, not text strings. A request may contain bytes that are not valid UTF-8.
- Received bytes have **no ending `\0`**. Never use `strlen`, `strcmp`, `strstr` or `atoi` on them. Use a
  pointer plus a length, as described in the [toolbox](../toolbox.md#strings-pointer-plus-length).
- Store method, target and headers as **offsets** into the read buffer, not as pointers. When the
  buffer grows, `realloc` may move it, and every old pointer becomes invalid.

## Must-have test

The **split test**: cut each valid request at every byte position, feed the two parts, and require
the same result as feeding it whole. Then feed it one byte at a time.
