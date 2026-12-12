# C11: request body reader

**Step:** 11 · **Pure** (the chunked decoder)

## Job

Find where a request body ends, limit its size, and either hand it over or discard it.

## Which kind of body?

| Headers | Body |
|---------|------|
| Neither of the two below | None |
| `Content-Length: N` | Exactly N bytes |
| `Transfer-Encoding: chunked` | Chunked |
| Both, or an invalid value | Already rejected by C3-R23 to C3-R26 |

## Chunked format

```
3;name=value\r\n     size in hex, optionally followed by an extension (ignore it)
abc\r\n              exactly that many bytes, then CRLF
0\r\n                size 0: the last chunk
X-Trailer: v\r\n     optional extra headers, called trailers (ignore them)
\r\n                 end
```

Like C3, the decoder is an incremental state machine, and needs the same split test.

## Rules

| ID | Rule |
|----|------|
| C11-R1 | `Content-Length` larger than `client_max_body_size`: 413 at once, before reading the body, then close. This also applies to a GET and to static files (observed). |
| C11-R2 | Chunked: count while reading, and answer 413 as soon as the limit is passed. |
| C11-R3 | An invalid chunk size such as `ZZ`: 400 (observed). Also protect against numbers too large for your integer type. |
| C11-R4 | If nobody needs the body (a POST to a static file), read and discard it, so that the next request starts in the right place. A `POST` with a 5-byte body followed by a pipelined `GET` gives 405, then 200 (observed). |
| C11-R5 | `Expect: 100-continue`: if you will read the body, first send `HTTP/1.1 100 Continue` and an empty line (observed with a proxied request). `curl` sends this header for large uploads and pauses if you ignore it. |
| C11-R6 | `client_body_timeout` (60s) applies between two reads, not to the whole body. |
| C11-R7 | Keep the whole body in memory; the size limit makes this safe. **Deviation:** nginx writes large bodies to a temporary file. |
