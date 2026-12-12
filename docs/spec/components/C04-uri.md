# C4: URI normalizer

**Step:** 4 · **Pure**

## Job

Turn the raw target from the parser into a clean path and a query. This is a **security**
component: a mistake here lets a client read files outside the website, an attack called
**path traversal**.

## Interface

```
normalize("/sub/%2e%2e/hello.txt?x=1") -> path "/hello.txt", query "x=1"
                                        | Error(400)
```

Keep the **raw** target too. The proxy (C12) and the access log (C10) need it.

## Order of operations

The order is part of the rule. In particular, decode **before** resolving `..`.

1. Cut off everything from `#` on.
2. Split at the first `?`. The query is kept exactly as it is.
3. Percent-decode the path, **once**.
4. Merge repeated slashes, and resolve `.` and `..` segments.

## Rules

| ID | Raw path | Result (all observed) |
|----|----------|-----------------------|
| C4-R1 | `/hello%2Etxt` | `/hello.txt` |
| C4-R2 | `/a%20b.txt` | `/a b.txt` |
| C4-R3 | `/a+b.txt` | `/a+b.txt`. Plus is **not** a space in a path |
| C4-R4 | `//hello.txt` | `/hello.txt` |
| C4-R5 | `/./hello.txt`, `/sub/../hello.txt` | `/hello.txt` |
| C4-R6 | `/sub/%2e%2e/hello.txt` | `/hello.txt`. Encoded dots count as dots |
| C4-R7 | `/sub%2findex.html` | `/sub/index.html`. An encoded slash counts as a slash |
| C4-R8 | `/../x`, `/%2e%2e/x` (above the root) | 400 |
| C4-R9 | `/%zz`, `/%` (invalid encoding) | 400 |
| C4-R10 | `/%00` (zero byte) | 400 |
| C4-R11 | `/sub/...` | Unchanged. Three dots are an ordinary name |
| C4-R12 | `/hello.txt#f` | `/hello.txt` |

Decode only once: `/%252e%252e/` becomes `/%2e%2e/`, a strange but harmless name. Decoding twice
would turn it into `/../`.

Decoding never makes text longer, so you can write the result into a buffer of the same size.

One project rule:

| ID | Rule |
|----|------|
| C4-R13 | The result always starts with `/`, keeps a trailing `/` if there was one, and contains no `.` or `..` segment. Check this with random input. |
