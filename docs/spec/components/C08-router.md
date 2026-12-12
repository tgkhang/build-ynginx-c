# C8: router

**Step:** 7 · **Pure**

## Job

Two decisions per request: which `server` block, then which `location` inside it.

## Decision 1: the server block

Several `server` blocks may listen on the same port. The `Host` header chooses between them. This
is called **virtual hosting**.

| ID | Rule |
|----|------|
| C8-R1 | Only servers listening on the port the connection arrived at are candidates. |
| C8-R2 | Before comparing, make the host lowercase, remove `:port` and one trailing dot. `A.TEST`, `a.test:8080` and `a.test.` all match `a.test` (observed). |
| C8-R3 | An exact `server_name` wins (observed). |
| C8-R4 | *Optional:* wildcards come next. `*.b.test` matches `x.b.test` and `x.y.b.test`, but not `b.test` (observed). |
| C8-R5 | No match, or no `Host` at all (HTTP/1.0): use the server marked `default_server` for that port (observed). |
| C8-R6 | No server is marked: use the **first** one in the file for that port (observed). |
| C8-R7 | Two `default_server` on one port is a config error: `a duplicate default server for 0.0.0.0:8080` (observed). |

## Decision 2: the location

| Syntax | Name | Matches when | Example |
|--------|------|--------------|---------|
| `location = /a` | Exact | The path is equal | Only `/a` |
| `location /a/` | Prefix | The path starts with it | `/a/x`, `/a/b/c` |
| `location ^~ /a/` | Prefix, skip regex | The path starts with it | Same, but no regex is tried |
| `location ~ \.php$` | Regex, case-sensitive | The pattern is found in the path | *Optional* |
| `location ~* \.png$` | Regex, any case | The pattern is found in the path | *Optional* |

Match against the **normalized** path from C4, without the query. Never use the raw target. Then:

| ID | Algorithm |
|----|-----------|
| C8-R8 | 1. An exact match ends the search. |
| C8-R9 | 2. Find the **longest** matching prefix. The order in the file does not matter. |
| C8-R10 | 3. If that prefix has `^~`, use it and stop. |
| C8-R11 | 4. Try the regexes in file order; the first match wins. |
| C8-R12 | 5. No regex matched: use the prefix from step 2. |
| C8-R13 | 6. Nothing matched at all: use the server block's own settings. |

| ID | Detail |
|----|--------|
| C8-R14 | Prefixes compare characters, not folders: `location /p3` also matches `/p3yy` (observed). |

## Worked example

```nginx
location = /               { A }
location /                 { B }
location /documents/       { C }
location ^~ /images/       { D }
location ~* \.(gif|jpg)$   { E }
```

| Path | Result (observed) | Why |
|------|-------------------|-----|
| `/` | A | Exact |
| `/index.html` | B | Only `/` matches |
| `/documents/document.html` | C | Longest prefix, no regex matches |
| `/images/1.gif` | D | `^~` prevents E |
| `/documents/1.jpg` | E | Regex beats a plain prefix |
| `/documents` | B | It does not start with `/documents/` |
| `/images/../documents/x` | C | It is normalized first |

Without regex support, `/documents/1.jpg` gives C. Write that down in your test.

A simple list, sorted longest first, is fast enough. nginx uses a tree; that is an optimization for
later.
