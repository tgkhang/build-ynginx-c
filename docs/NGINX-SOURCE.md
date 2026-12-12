# Reading the nginx source

You write in the same language as nginx, so you can compare your solution with the original:
<https://github.com/nginx/nginx>.

**Try the step yourself first, then read.** Reading first turns the project into copying. Read for the idea,
not line by line.

## Which files for which step

| Step | Files under `src/` | Look for |
|------|--------------------|----------|
| 1 | `core/ngx_connection.c` | `ngx_open_listening_sockets` |
| 2 | `event/ngx_event.c`, `event/ngx_event_accept.c`, `event/modules/ngx_epoll_module.c` | `ngx_process_events_and_timers`, `ngx_event_accept`, `ngx_epoll_process_events` |
| 3 | `http/ngx_http_parse.c`, `http/ngx_http_request.c` | `ngx_http_parse_request_line`, `ngx_http_parse_header_line` |
| 4 | `http/ngx_http_parse.c`, `http/modules/ngx_http_static_module.c`, `http/modules/ngx_http_index_module.c`, `http/ngx_http_header_filter_module.c`, `http/ngx_http_special_response.c` | `ngx_http_parse_complex_uri`, `ngx_http_static_handler` |
| 5 | `http/ngx_http_request.c`, `event/ngx_event_timer.c` | `ngx_http_set_keepalive`, `ngx_event_expire_timers` |
| 6 | `core/ngx_conf_file.c` | `ngx_conf_parse`, `ngx_conf_read_token` |
| 7 | `http/ngx_http_core_module.c`, `http/ngx_http_request.c` | `ngx_http_core_find_location`, `ngx_http_find_virtual_server` |
| 8 | `os/unix/ngx_process_cycle.c`, `os/unix/ngx_process.c`, `core/ngx_cycle.c` | `ngx_master_process_cycle`, `ngx_spawn_process` |
| 9 | `core/ngx_buf.c`, `os/unix/ngx_writev_chain.c`, `os/unix/ngx_linux_sendfile_chain.c` | `ngx_linux_sendfile_chain` |
| 10 | `http/modules/ngx_http_log_module.c`, `core/ngx_log.c` | `ngx_http_log_handler` |
| 11 | `http/ngx_http_request_body.c`, `http/ngx_http_parse.c` | `ngx_http_parse_chunked` |
| 12 | `http/ngx_http_upstream.c`, `http/modules/ngx_http_proxy_module.c`, `event/ngx_event_connect.c` | `ngx_http_upstream_connect`, `ngx_http_proxy_create_request` |
| 13 | `http/ngx_http_upstream_round_robin.c` | `ngx_http_upstream_get_peer` |

## Reading nginx's C

| You see | It means |
|---------|----------|
| `ngx_str_t` | Pointer plus length, like your own string type |
| `ngx_int_t` with `NGX_OK`, `NGX_AGAIN`, `NGX_ERROR`, `NGX_DECLINED` | Return codes. `NGX_AGAIN` means "would block, call me later" |
| `ngx_pool_t`, `ngx_palloc` | Memory freed all at once when the request ends |
| `c`, `r`, `rev`, `wev` | Connection, request, read event, write event |
| `rev->handler = ...` | The state machine: the function to call at the next event. Your version can use an `enum` and a `switch` |
| `ngx_buf_t`, `ngx_chain_t` | A piece of output, and a linked list of pieces |

## Extras

Ideas for after step 13:

| Idea | nginx file | Library |
|------|------------|---------|
| gzip | `http/modules/ngx_http_gzip_filter_module.c` | zlib |
| TLS (https) | `event/ngx_event_openssl.c` | OpenSSL |
| Rate limiting | `http/modules/ngx_http_limit_req_module.c` | none |
| Fuzzing your parsers | | AFL++ or libFuzzer |
| Proxy cache | `http/ngx_http_file_cache.c` | none |
