# Toolbox: C for this project

Which function does what, what to know first, and the C mistakes that cost the most time.
The rules themselves are in [components/](components/).

## PART 1: which function does what

| Idea | Function | Header | Step |
|------|----------|--------|------|
| Listening socket | `socket`, `setsockopt` (`SO_REUSEADDR`), `bind`, `listen` | `sys/socket.h`, `netinet/in.h` | 1 |
| Take a client | `accept`; `accept4` with `SOCK_NONBLOCK` from step 2 | `sys/socket.h` | 1, 2 |
| Port number to network byte order | `htons` | `arpa/inet.h` | 1 |
| Non-blocking mode | `fcntl` with `O_NONBLOCK` | `fcntl.h` | 2 |
| Event loop | `epoll_create1`, `epoll_ctl`, `epoll_wait` | `sys/epoll.h` | 2 |
| Would block | Result -1 and `errno == EAGAIN` | `errno.h` | 2 |
| Compare bytes | `memcmp`; `strncasecmp` for header names | `string.h`, `strings.h` | 3 |
| File information | `open`, then `fstat` on the fd | `fcntl.h`, `sys/stat.h` | 4 |
| HTTP dates | `gmtime_r`, `strftime` | `time.h` | 4 |
| Monotonic clock | `clock_gettime(CLOCK_MONOTONIC)` | `time.h` | 5 |
| Text to number | `strtol`, only on text with an ending `\0` | `stdlib.h` | 6 |
| Processes | `fork`, `waitpid` | `unistd.h`, `sys/wait.h` | 8 |
| Signals | `sigaction`, `kill` | `signal.h` | 8 |
| Several buffers in one write | `writev` | `sys/uio.h` | 9 |
| File to socket | `sendfile` | `sys/sendfile.h` | 9 |
| Host name to address | `getaddrinfo`, at startup only | `netdb.h` | 12 |
| Result of a non-blocking connect | `getsockopt` with `SO_ERROR` | `sys/socket.h` | 12 |

Each function has a manual page at <https://man7.org/linux/man-pages/>. Always read the
sections **Return value** and **Errors**.

**Don't use** libevent, libuv, http-parser or similar libraries. They contain the part you want
to learn.

## PART 2: C to know before each step

| Before step | C topics |
|-------------|----------|
| 1 | Functions, `struct`, pointers, arrays, `char` buffers, `errno` and `perror`, header files |
| 2 | `malloc` and `free`, `enum` and `switch` as a state machine, pointer to struct, `static` functions |
| 3 | Pointer plus length, offsets, unsigned bytes |
| 4 | File descriptors for files, `snprintf` and its return value |
| 5 | 64-bit integers for time (`int64_t` milliseconds) |
| 6 | Growing arrays with `realloc`, trees of structs, `strtol` error checks |
| 7 | Nothing new |
| 8 | `volatile sig_atomic_t`, and what is allowed in a signal handler |

If you know C++ but not plain C, this is what is missing:

| C++ | C |
|-----|---|
| `std::string` | Pointer plus length, or a `char` array ending in `\0` |
| `std::vector` | Pointer, length and capacity, grown with `realloc` |
| `std::map` | An array you search, or your own structure |
| Constructor and destructor | `thing_init` and `thing_free` functions that you call yourself |
| Exceptions | Return codes, checked after every call |
| References | Pointers |
| Classes | One `.h` and `.c` pair per component |

A good companion for steps 1 and 2 is *Beej's Guide to Network Programming* (free online).

## PART 3: four patterns to use everywhere

### Strings: pointer plus length

A C string ends at the first zero byte. Network data has no such ending. nginx therefore uses a
small struct, and so should you:

```c
typedef struct {
    const char *data;   /* not zero-terminated */
    size_t      len;
} str_t;
```

Write small helpers such as "equals", "equals ignoring case" and "starts with". Print one with
`printf("%.*s", (int)s.len, s.data)`.

### Growing buffer

Pointer, used length, capacity. Keep the maximum size next to it, and refuse to grow beyond it.
After a successful `realloc`, the old pointer is invalid. If `realloc` fails, the old memory still
exists and is still yours.

### One owner

For every `malloc` and every fd, decide which struct owns it and which **one** function releases
it. Write it in a comment in the header. After `free(p)`, set `p = NULL`; after `close(fd)`, set
`fd = -1`.

### Clean up in one place

When a function acquires several things, jump to one cleanup section:

```c
int load(const char *path)
{
    int   result = -1;
    char *data = NULL;
    int   fd = open(path, O_RDONLY);
    if (fd < 0) goto done;

    data = malloc(SIZE);
    if (data == NULL) goto done;

    /* ... the work ... */
    result = 0;

done:
    free(data);                 /* free(NULL) is allowed */
    if (fd >= 0) close(fd);
    return result;
}
```

The config is different: allocate all of it from one block (an **arena**) and free it all at once.
nginx calls this a pool, and uses it for requests too.

## PART 4: mistakes to expect

| Mistake | What happens | Prevention |
|---------|--------------|------------|
| `strlen`, `strstr`, `atoi` or `%s` on received bytes | Reads beyond the buffer | Pointer plus length |
| `char c` holding a byte above 127 | `c` can be negative, so comparisons and array indexes go wrong | `unsigned char` |
| `if (n < 0)` where `n` is a `size_t` | Never true | `ssize_t` for the results of `read` and `write` |
| `a - b` on two `size_t` values with `b > a` | A gigantic number | Compare before subtracting |
| `strcpy`, `strcat`, `sprintf` | Buffer overflow | `snprintf`, and check the result |
| `errno` read after another call | Wrong error | Save it immediately |
| `read` interrupted by a signal (`EINTR`) | Treated as a broken connection | Try again |
| Pointer into a buffer that was grown | Use-after-free | Offsets |
| Freeing a connection in the middle of an event batch | Use-after-free | [C1, freeing safely](components/C01-event-loop.md#freeing-a-connection-safely-in-c) |
| `SIGPIPE` not ignored | The server disappears without a message | `signal(SIGPIPE, SIG_IGN)` at startup |

## PART 5: tools that find them

| Tool | Command | Finds |
|------|---------|-------|
| Compiler warnings | `make` | Type errors, suspicious code. Fix every warning |
| **Sanitizers** | Built into `make` and `make test` | Overflow, use-after-free, leaks and undefined behaviour, with the exact line |
| Static analysis | `make analyze` | Leaks and bad pointers on paths that your tests never take |
| Debugger | `ASAN_OPTIONS=detect_leaks=0 gdb --args build/debug/ynginx ...` | Where you are, and why |
| System call trace | `strace -f build/release/ynginx ...` | What you really ask the OS to do |

**Reading a sanitizer report:** the first `ERROR` line names the mistake. Then find the first line
that mentions a file in `src/`: that is where it happened. Further down, "allocated by" and "freed
by" show the history of that memory.

Leaks are reported only when the program **exits normally**, by returning from `main` or calling
`exit`. A server stopped with Ctrl+C reports nothing. Until you handle signals in step 8, let unit
tests check each module for leaks.

## Quick summary

| Question | Short answer |
|----------|--------------|
| How do I store received text? | Pointer plus length, never a C string |
| Why offsets and not pointers? | `realloc` may move the buffer |
| Who frees this? | Exactly one owner, named in the header |
| When may I free a connection? | After the whole event batch |
| What do I do first when it crashes? | Read the sanitizer report from the top |
