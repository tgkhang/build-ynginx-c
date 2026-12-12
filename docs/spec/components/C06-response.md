# C6: response writer

**Steps:** 4, then 9 (efficient output) · **Pure** until step 9

## Job

Turn "status + headers + body source" into bytes for the output queue of [C2](C02-connection.md).

## Shape of a response

Observed from nginx with `server_tokens off`, for `GET /hello.txt`:

```
HTTP/1.1 200 OK
Server: nginx
Date: Fri, 11 Dec 2026 16:49:25 GMT
Content-Type: text/plain
Content-Length: 6
Last-Modified: Fri, 11 Dec 2026 16:49:16 GMT
Connection: keep-alive
ETag: "6b1c298c-6"
Accept-Ranges: bytes
```

| ID | Rule |
|----|------|
| C6-R1 | The version is always `HTTP/1.1`, even for an HTTP/1.0 client (observed). |
| C6-R2 | Always send `Server: ynginx`, `Date` (in GMT) and `Connection`. |
| C6-R3 | Every response with a body has a correct `Content-Length`, or is chunked (C12). |
| C6-R4 | A response to `HEAD` has the same headers as for `GET`, including `Content-Length`, and **no body**. This includes error responses (observed). |
| C6-R5 | A 304 has no body, no `Content-Type` and no `Content-Length` (observed). |
| C6-R6 | A 200 for a file includes `Last-Modified`. `ETag` is optional: it is the modification time and the size, both in hex. |
| C6-R7 | Don't send `Accept-Ranges`. Range requests are out of scope, so it would be a false promise. |
| C6-R8 | Never let CR or LF from a client into a header value, such as the path in `Location`. Otherwise the client can insert its own headers. |

## Error and redirect pages

Every 301, 4xx and 5xx response has this body, with each line ending in CRLF and
`Content-Type: text/html`:

```html
<html>
<head><title>404 Not Found</title></head>
<body>
<center><h1>404 Not Found</h1></center>
<hr><center>nginx</center>
</body>
</html>
```

| ID | Rule |
|----|------|
| C6-R9 | Use nginx's own reason texts, below. |
| C6-R10 | Write `nginx`, not `ynginx`, in the page footer. `compare.sh` compares `Content-Length` even for error pages, and one extra letter makes every such case fail. The 404 page above is exactly 146 bytes. |

| Code | Text | Code | Text |
|------|------|------|------|
| 200 | OK | 413 | Request Entity Too Large |
| 301 | Moved Permanently | 414 | Request-URI Too Large |
| 304 | Not Modified | 500 | Internal Server Error |
| 400 | Bad Request | 501 | Not Implemented |
| 403 | Forbidden | 502 | Bad Gateway |
| 404 | Not Found | 504 | Gateway Time-out |
| 405 | Not Allowed | 505 | HTTP Version Not Supported |

## Efficient output (step 9)

| ID | Rule |
|----|------|
| C6-R11 | The output is a list of pieces: memory blocks and file ranges. |
| C6-R12 | Headers and small bodies go out in one `writev` call (one system call, several buffers). |
| C6-R13 | File ranges use `sendfile`, which copies from file to socket inside the OS, without passing through your program. |
| C6-R14 | A partial write can stop in the middle of any piece. Resuming must not lose or repeat a byte. |
