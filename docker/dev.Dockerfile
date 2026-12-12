# Linux box with the compiler, the debugger and the tools the test scripts need.
FROM debian:trixie-slim

RUN apt-get update \
 && apt-get install -y --no-install-recommends \
    gcc libc6-dev make gdb clang-format python3 git ca-certificates \
    curl wrk netcat-openbsd strace procps lsof \
 && rm -rf /var/lib/apt/lists/*

WORKDIR /work
