#!/usr/bin/env bash
# End-to-end HTTP/2 client test against hyper-h2 over TLS. usage: run_h2_client_test.sh <test-binary>
# Needs: python3 + h2 (pip install h2), openssl. Skips (exit 0) when they are missing.
set -u
BIN="$1"
HERE="$(cd "$(dirname "$0")" && pwd)"
python3 -c "import h2" 2>/dev/null || { echo "SKIP: python3 h2 not importable (pip install h2)"; exit 0; }
command -v openssl >/dev/null || { echo "SKIP: openssl not found"; exit 0; }
W="$(mktemp -d)"; PIDS=""
trap 'kill $PIDS 2>/dev/null; rm -rf "$W"' EXIT
openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:prime256v1 -nodes -days 2 -keyout "$W/k.pem" -out "$W/c.pem" \
  -subj "/CN=localhost" -addext "subjectAltName=DNS:localhost" 2>/dev/null
PORT=$((20000 + RANDOM % 20000))
python3 "$HERE/h2_server.py" "$PORT" "$W/c.pem" "$W/k.pem" "$W/err.log" & PIDS=$!
for _ in $(seq 1 80); do (echo > "/dev/tcp/127.0.0.1/$PORT") 2>/dev/null && break; sleep 0.1; done
rc=0
export SSL_CERT_FILE="$W/c.pem" ASAN_OPTIONS=detect_leaks=0
t() { "$BIN" localhost "$PORT" "$@" || rc=1; }
t /ok ok 1000 200
t /empty ok 0 204
t /missing ok 9 404
t /big ok 5000000 200
t /slow ok 500 200
t /chop ok 700 200
t /padded ok 3000000 200
t /early ok 50 200
t /trailers ok 60 200
t /bighead ok 70 200
t /pings ok 80 200
t /goaway ok 90 200
t /mux mux
t /ok again /next/2500000 2500000
t /noroom fail -7 7
t /reset fail -7 2
t /h11 fail -7 13
t /cut fail -4 0
if [ -s "$W/err.log" ]; then echo "FAIL: the server objected to the client:"; cat "$W/err.log"; rc=1; fi
exit $rc
