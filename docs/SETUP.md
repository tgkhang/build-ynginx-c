# Setup

ynginx uses `epoll`, `fork` and `sendfile`, which exist only on Linux. On Windows, edit in your
normal editor and compile inside a Linux container. You need Docker Desktop, and nothing else.

## The three services

| Service | What | Port on Windows |
|---------|------|-----------------|
| `nginx` | Real nginx, the reference (`conf/nginx.conf`) | 8081 |
| `ynginx` | Your server, release build (`conf/ynginx.conf`) | 8082 |
| `dev` | Linux shell with gcc, make, gdb, strace, curl, wrk and nc | 8083 |

The Rust project `build-ynginx` uses the same ports. Run `docker compose down` there before starting
these.

## First time

```sh
docker compose build dev                 # a few minutes
docker compose up -d nginx
curl -i http://localhost:8081/           # real nginx answers
docker compose run --rm dev make test    # the skeleton's tests pass
```

In PowerShell, write `curl.exe` instead of `curl`.

## Daily work

Keep one Linux shell open and edit in Windows. The folder is shared, so changes appear immediately.

```sh
docker compose run --rm --service-ports dev
```

Inside it:

```sh
make                                     # compile
build/debug/ynginx --port 8080           # run; reach it from Windows on localhost:8083
make test                                # all tests
```

Open a second shell into the same container with
`docker exec -it $(docker ps -qf name=ynginx-c-dev) bash`.

Compare with real nginx:

```sh
# in Windows: build your release image and start both servers
docker compose up -d --build nginx ynginx
# then
docker compose run --rm dev bash scripts/compare.sh
```

## Editor

VS Code on Windows does not know Linux headers, so it underlines `#include <sys/epoll.h>` in red even though
the code compiles. Two ways around that:

| Way | How |
|-----|-----|
| **Dev Containers** (recommended) | Install the "Dev Containers" extension and run "Reopen in Container". The settings are in `.devcontainer/`. You get completion and a terminal inside Linux |
| Plain | Ignore the red lines and trust `make` |

## Without Docker

In WSL or a Linux virtual machine:

```sh
sudo apt install gcc make gdb clang-format python3 curl wrk netcat-openbsd strace
make test
```

## Problems

| Problem | Solution |
|---------|----------|
| `port is already allocated` | Something else uses 8081-8083; often the Rust project's containers |
| `bad interpreter` or `\r: command not found` | Windows line endings. `.gitattributes` prevents this; run `git add --renormalize .` after the first commit |
| `AddressSanitizer` in the output | Not a setup problem: it found a bug in your code. See [toolbox, PART 5](spec/toolbox.md#part-5-tools-that-find-them) |
