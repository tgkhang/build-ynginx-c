# C10: logging

**Step:** 10

## Access log: one line per finished request

This is nginx's `combined` format:

```
127.0.0.1 - - [11/Dec/2026:16:50:06 +0000] "GET /hello.txt?z HTTP/1.1" 200 6 "http://r/" "x\x22y"
```

The fields are: client IP, a fixed `-`, user name (always `-` here), local time, request line,
status, body bytes, `Referer` header, `User-Agent` header.

| ID | Rule |
|----|------|
| C10-R1 | The request line is the raw one, before normalization (observed). |
| C10-R2 | Bytes are **body** bytes only. For `HEAD` it is 0 (observed). |
| C10-R3 | A missing value is written as `-` (observed). |
| C10-R4 | `"`, `\` and unprintable bytes are written as `\xHH` (observed for `"`). Otherwise a client could fake log lines. |
| C10-R5 | A request whose headers timed out is logged with status 408, although no response was sent. A connection that sent nothing is not logged (observed). |
| C10-R6 | Log when the response is finished or abandoned, with the bytes actually sent. |
| C10-R7 | Collect lines in memory and write them when the buffer is full, at least once per second, and on exit. One system call per request is slow. |

## Error log

```
2026/12/11 16:49:17 [info] 30#30: *3 client sent invalid host header while reading client request headers, client: 127.0.0.1
```

The fields are: date, time, level, process id `#` thread id, connection number, message.

| ID | Rule |
|----|------|
| C10-R8 | Levels, from most to least serious: `emerg`, `alert`, `crit`, `error`, `warn`, `notice`, `info`, `debug`. `error_log path warn;` writes `warn` and everything more serious. |
| C10-R9 | Write errors immediately, not buffered: you need them most when the program crashes. |
| C10-R10 | Client mistakes (400) are `info`. Problems on your side (cannot open a file, upstream down) are `error`. |
| C10-R11 | If writing a log fails, keep serving. |
