# C7: configuration

**Step:** 6 · **Pure** (except reading the file)

## Job

Turn the text of a config file into typed settings, or into an error with a file name and line
number.

## The language

```nginx
worker_processes 2;              # simple directive: name, arguments, ";"
http {                           # block directive: name, arguments, "{ ... }"
    server {
        root "/my site";         # quotes allow spaces
    }
}
```

A **directive** is one instruction. A **context** is the block it stands in; `main` means outside
any block. Each directive is allowed only in certain contexts.

## Three stages

Build and test them separately.

| Stage | Input → output | Errors it finds |
|-------|----------------|-----------------|
| 1. Tokenizer | text → words, `;`, `{`, `}`, each with a line number | Bad quoting |
| 2. Parser | tokens → tree of `name, args, line, children` | Missing `;`, extra `}`, unexpected end of file |
| 3. Builder | tree → typed `Config` | Unknown directive, wrong context, wrong argument count, bad value |

Stages 1 and 2 know nothing about what `listen` means.

## Tokenizer rules

| ID | Rule |
|----|------|
| C7-R1 | Words are separated by spaces, tabs and newlines. Newlines have no other meaning. |
| C7-R2 | `#` at the **start** of a word begins a comment that runs to the end of the line. |
| C7-R3 | `"..."` and `'...'` make one word. Special characters inside lose their meaning. |
| C7-R4 | A backslash escapes the next character. |
| C7-R5 | After a closing quote, only whitespace, `;`, `{` or `)` may follow. `"/a"b` is an error: `unexpected "b"` (observed). |

## Directives

| Directive | Context | Arguments | Default | Step |
|-----------|---------|-----------|---------|------|
| `worker_processes` | main | number or `auto` | 1 | 8 |
| `pid` | main | path | | 8 |
| `error_log` | main, http, server, location | path, optional level | | 10 |
| `events { }` | main | none; the block is required | | 6 |
| `worker_connections` | events | number | 512 | 6 |
| `http { }` | main | none | | 6 |
| `server { }` | http | none | | 6 |
| `listen` | server | `port` or `addr:port`, optional `default_server` | 80 | 6, 7 |
| `server_name` | server | names | `""` | 7 |
| `location { }` | server | optional modifier, then a path (see [C8](C08-router.md)) | | 7 |
| `types { }` | http, server, location | none; each line inside is a type and its extensions | | 6 |
| `default_type` | http, server, location | type | `text/plain` | 6 |
| `root` | http, server, location | path | `html` | 6 |
| `index` | http, server, location | names | `index.html` | 6 |
| `client_header_timeout` | http, server | time | 60s | 6 |
| `keepalive_timeout` | http, server, location | time | 75s | 6 |
| `send_timeout` | http, server, location | time | 60s | 6 |
| `sendfile`, `server_tokens`, `absolute_redirect` | http, server, location | `on` or `off` | just accept them | 6 |
| `client_max_body_size` | http, server, location | size | 1m | 11 |
| `client_body_timeout` | http, server, location | time | 60s | 11 |
| `access_log` | http, server, location | path, or `off` | | 10 |
| `proxy_pass` | location | URL | | 12 |
| `proxy_connect_timeout`, `proxy_send_timeout`, `proxy_read_timeout` | http, server, location | time | 60s | 12 |
| `upstream { }` | http | name | | 13 |

A **time** is `30`, `30s`, `5m` or `500ms`. A **size** is `1024`, `8k` or `1m`.

`include` is not required: `conf/ynginx.conf` avoids it. Add it later if you like.

| ID | Builder rule |
|----|--------------|
| C7-R6 | **Inheritance:** a value not set in a block comes from the block around it. `root` in `http` applies to every server that has no `root` of its own. Work this out while loading, so that request handling never searches upward. |
| C7-R7 | `types` is inherited as a whole: a new `types` block replaces the outer one, it is not merged. |
| C7-R8 | Directives may come in any order. `root` written after a `location` still applies to that location, so resolve inheritance only after reading the whole block. |

## Error messages

Observed output of `nginx -t`. The format is `nginx: [emerg] <message> in <file>:<line>`. Use
`ynginx:` as the prefix.

| ID | Mistake | Message |
|----|---------|---------|
| C7-R9 | `listen 80` followed by `}` (missing `;`) | `unexpected "}"`, on the line of the `}` |
| C7-R10 | One `}` too many | `unexpected "}"` |
| C7-R11 | One `}` too few | `unexpected end of file, expecting "}"` |
| C7-R12 | Quote never closed | `unexpected end of file, expecting ";" or "}"` |
| C7-R13 | A lone `;` | `unexpected ";"` |
| C7-R14 | `foo bar;` | `unknown directive "foo"` |
| C7-R15 | `listen` directly in `http` | `"listen" directive is not allowed here` |
| C7-R16 | `root;` or `root a b;` | `invalid number of arguments in "root" directive` |
| C7-R17 | `root` twice in one block | `"root" directive is duplicate` |
| C7-R18 | `keepalive_timeout abc;` | `"keepalive_timeout" directive invalid value` |
| C7-R19 | `listen 99999;` | `invalid port in "99999" of the "listen" directive` |
| C7-R20 | `http;` | `directive "http" has no opening "{"` |
| C7-R21 | `root /a { }` | `directive "root" is not terminated by ";"` |
| C7-R22 | The same location twice | `duplicate location "/a"` |
| C7-R23 | No `events` block | `no "events" section in configuration` (no file and line) |

With a missing `;`, the next line's words become extra arguments. `root /a` followed by
`index b;` therefore reports a wrong number of arguments **on the second line**. If your parser does the
same, it is right.

## Command line

| ID | Command | Behaviour |
|----|---------|-----------|
| C7-R24 | `ynginx -t -c file`, valid | Prints both lines below to stderr, exit code 0 |
| C7-R25 | `ynginx -t -c file`, invalid | Prints the error, then `ynginx: configuration file <file> test failed`, exit code 1 |
| C7-R26 | `ynginx -c file`, invalid | Prints the error, exit code 1, opens no port |

```
ynginx: the configuration file <file> syntax is ok
ynginx: configuration file <file> test is successful
```
