# C5: static file handler

**Step:** 4 · **Needs:** [C4](C04-uri.md) (safe path), [C6](C06-response.md) (response)

## Job

Given a method, a normalized path and settings (`root`, `index`, `types`), decide on one result: a
file, a redirect, or an error status. It does not write to the client.

## From path to file

**`root`** is the folder the website lives in. The file name is `root` **followed by** the whole
path: root `/www` and path `/sub/a.txt` give `/www/sub/a.txt`.

> **Trap:** `snprintf` cuts off text that does not fit, without an error. If `root` plus the path is longer than
> your buffer, you would open a **different** file. Compare its return value with the buffer size, and
> answer 414 when the path is too long.

## Decision table

Check from top to bottom; the first match wins.

| ID | Situation | Result (all observed) |
|----|-----------|-----------------------|
| C5-R1 | Method is not GET, HEAD or POST | 405, even if the file does not exist |
| C5-R2 | Path ends in `/`, the folder exists and has an index file | Continue with the index file, from R6 on |
| C5-R3 | Path ends in `/`, the folder exists, no index file | 403 |
| C5-R4 | Nothing exists at that path. `/hello.txt/` also counts as nothing | 404 |
| C5-R5 | Path is a folder without a trailing `/` | 301 to the same path plus `/`, query kept: `/sub?x=1` → `/sub/?x=1` |
| C5-R6 | The file exists but permission is denied | 403 |
| C5-R7 | Method is POST and the file exists | 405 |
| C5-R8 | `If-Modified-Since` equals the file's modification time | 304, no body |
| C5-R9 | Otherwise | 200 with the file. An empty file is a normal 200 with length 0 |

- R5 exists so that relative links work: on `/sub`, a link to `a.css` would point to `/a.css`
  instead of `/sub/a.css`.
- R8 is an **equality** test, to the second. A later date also gives 200 (observed). The format is
  `Fri, 11 Dec 2026 16:49:16 GMT`.
- `Location` contains only the path, because the project's configs set `absolute_redirect off`.
  Percent-encode special characters in it again.

## More rules

| ID | Rule |
|----|------|
| C5-R10 | `index a.html b.html;` tries each name in order. |
| C5-R11 | `Content-Type` comes from the extension, ignoring letter case. Unknown or missing extension: `default_type`. No `charset` is added (observed). |
| C5-R12 | Open the file first, then ask the **open file** for its size and type. If you check by name and then open, the file can change in between. |
| C5-R13 | Any other I/O error is a 500 plus an error log line, never a crash. |
| C5-R14 | If a file gets shorter while being sent, close the connection. The promised `Content-Length` can no longer be met. |

Symbolic links are followed, as in nginx.
