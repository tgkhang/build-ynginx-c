# ynginx in C

A learning project: a simple version of [nginx](https://github.com/nginx/nginx), written by hand in C and tested
against the real one.

- **Language:** C17, Linux, no libraries beyond the C library
- **Goal (v1):** a static file server with an event loop, keep-alive, a config file, virtual hosts and locations
- **Optional (v2):** worker processes, reload, reverse proxy, load balancing

## Start here

1. [docs/SETUP.md](docs/SETUP.md): get the environment running
2. [docs/spec/](docs/spec/README.md): concepts, components, step-by-step tasks, acceptance criteria
3. [docs/spec/03-steps.md](docs/spec/03-steps.md#step-1-blocking-server): begin with step 1

Also useful: [docs/spec/toolbox.md](docs/spec/toolbox.md) (C functions and typical mistakes),
[docs/TESTING.md](docs/TESTING.md), [docs/NGINX-SOURCE.md](docs/NGINX-SOURCE.md).

## Quick start

```sh
docker compose up -d nginx                       # real nginx on localhost:8081
docker compose run --rm --service-ports dev      # Linux shell; port 8080 in it is localhost:8083
make && make test
```

## Commands (inside the Linux shell)

| Command | What |
|---------|------|
| `make` | Debug build with memory checks: `build/debug/ynginx` |
| `make test` | Unit and integration tests |
| `make check` | Everything CI runs. Use it before each commit |
| `make fmt` | Format the code |
| `make analyze` | Search for bugs without running the program |
| `make release` | Fast build: `build/release/ynginx` |
| `bash scripts/compare.sh` | Compare with real nginx |
| `bash scripts/bench.sh` | Load test both |

## Layout

```
src/                 your code; every .c file here is compiled automatically
tests/unit/          C tests, one program per test_*.c
tests/integration/   Python tests that talk to the running server
conf/                nginx.conf for real nginx, ynginx.conf for yours
www/                 the test website, served by both
scripts/             compare.sh and bench.sh
docs/                setup, testing, specification
docker/              release and development images
```
