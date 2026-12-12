#!/usr/bin/env bash
# Load-test real nginx and ynginx with the same workload and print both results.
#
#   docker compose run --rm dev bash scripts/bench.sh [uri]
#
# Tune with DURATION=30s CONNS=500 THREADS=4. Look at Requests/sec, latency,
# and above all "Socket errors" / "Non-2xx" lines: those must be zero.
set -eu

REF="${REF:-nginx:8080}"
MINE="${MINE:-ynginx:8080}"
URI="${1:-/}"
DURATION="${DURATION:-10s}"
CONNS="${CONNS:-100}"
THREADS="${THREADS:-2}"

for target in "nginx=$REF" "ynginx=$MINE"; do
    name=${target%%=*}
    host=${target#*=}
    echo "=== $name ($host$URI) ==="
    wrk -t"$THREADS" -c"$CONNS" -d"$DURATION" --latency "http://$host$URI"
    echo
done
