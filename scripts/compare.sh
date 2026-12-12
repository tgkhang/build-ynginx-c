#!/usr/bin/env bash
# Differential test: send the same requests to real nginx (the reference) and to
# ynginx, then report every difference in status code, important headers or body.
#
#   docker compose up -d --build nginx ynginx
#   docker compose run --rm dev bash scripts/compare.sh
#
# Override targets with REF=host:port MINE=host:port.
# Add a case at the bottom whenever you implement a new behaviour.
set -u

REF="${REF:-nginx:8080}"
MINE="${MINE:-ynginx:8080}"

# Date, Server, ETag, Last-Modified differ legitimately, so only these are compared.
HEADERS=(content-type content-length location connection)

pass=0
fail=0

# Print a comparable summary of one response, fetched with curl.
http_snapshot() { # host method path [extra curl args...]
    local host=$1 method=$2 path=$3
    shift 3
    local tmp status
    tmp=$(mktemp -d)
    local mode=(-X "$method")
    [ "$method" = HEAD ] && mode=(--head)
    status=$(curl -s --path-as-is --max-time 5 "${mode[@]}" "$@" \
        -o "$tmp/body" -D "$tmp/headers" -w '%{http_code}' "http://$host$path")
    echo "status: $status"
    for h in "${HEADERS[@]}"; do
        grep -i "^$h:" "$tmp/headers" | tr -d '\r' | tr '[:upper:]' '[:lower:]'
    done
    # error pages contain the server name, so bodies are only compared for 2xx
    case $status in 2*) echo "body-sha256: $(sha256sum <"$tmp/body" | cut -d' ' -f1)" ;; esac
    rm -rf "$tmp"
}

# Send raw bytes (a printf format) and print only the status code.
# Used for malformed requests that curl refuses to send.
raw_snapshot() { # host request
    local line
    # shellcheck disable=SC2059
    line=$(printf "$2" | nc -w 3 "${1%:*}" "${1#*:}" | head -n1 | tr -d '\r')
    echo "status: $(echo "$line" | cut -d' ' -f2)"
}

check() { # name ref-output mine-output
    if [ "$2" = "$3" ]; then
        pass=$((pass + 1))
        echo "PASS  $1"
    else
        fail=$((fail + 1))
        echo "FAIL  $1"
        diff <(echo "$2") <(echo "$3") | sed -n 's/^< /    nginx:  /p; s/^> /    ynginx: /p'
    fi
}

http_case() { check "$*" "$(http_snapshot "$REF" "$@")" "$(http_snapshot "$MINE" "$@")"; }
raw_case() { check "$1" "$(raw_snapshot "$REF" "$2")" "$(raw_snapshot "$MINE" "$2")"; }

for host in "$REF" "$MINE"; do
    if ! curl -s -o /dev/null --max-time 3 "http://$host/"; then
        echo "cannot reach $host, is it running? (docker compose up -d --build nginx ynginx)"
        exit 2
    fi
done
echo "Comparing nginx ($REF) with ynginx ($MINE)"

echo "--- step 3: request parser ---"
raw_case "HTTP/1.0 without Host" 'GET / HTTP/1.0\r\n\r\n'
raw_case "HTTP/1.1 without Host" 'GET / HTTP/1.1\r\nConnection: close\r\n\r\n'
raw_case "garbage request line" 'HELLO\r\n\r\n'
raw_case "lowercase method" 'get / HTTP/1.0\r\n\r\n'
raw_case "unsupported version" 'GET / HTTP/3.0\r\n\r\n'
raw_case "header without colon (nginx ignores it: 200)" 'GET / HTTP/1.0\r\nBadHeader\r\n\r\n'

echo "--- step 4: static files ---"
http_case GET /
http_case GET /index.html
http_case HEAD /
http_case GET /hello.txt
http_case GET /style.css
http_case GET /missing.html
http_case GET /sub
http_case GET /sub/
http_case GET /hello%2Etxt
http_case GET /../etc/passwd
http_case POST /
http_case DELETE /

echo "--- step 5: keep-alive ---"
http_case GET / -H 'Connection: close'
http_case GET / --http1.0

echo
echo "passed: $pass  failed: $fail"
[ "$fail" -eq 0 ]
