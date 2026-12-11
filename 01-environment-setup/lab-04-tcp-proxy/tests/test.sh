#!/bin/sh

set -eu

HTTP_URL="${HTTP_URL:-http://127.0.0.1:8080}"
REDIS_HOST="${REDIS_HOST:-127.0.0.1}"
REDIS_PORT="${REDIS_PORT:-6379}"

if ! command -v redis-cli >/dev/null 2>&1; then
    echo "FAIL: redis-cli is required for the Redis checks. Install the Redis CLI and try again." >&2
    exit 1
fi

TEST_KEY="envoy:lab04:smoke:$$"

redis_cmd() {
    timeout 10s redis-cli \
        -h "$REDIS_HOST" \
        -p "$REDIS_PORT" \
        --raw "$@"
}

cleanup() {
    redis_cmd DEL "$TEST_KEY" >/dev/null 2>&1 || true
}

trap cleanup EXIT

echo "Running Lab 04 smoke tests..."

# Test HTTP listener
if ! STATUS=$(curl -sS \
    --max-time 10 \
    -o /dev/null \
    -w "%{http_code}" \
    "$HTTP_URL/"); then
    echo "FAIL: could not reach $HTTP_URL. Start the port-forward: kubectl port-forward svc/envoy-service 8080:80 6379:6379" >&2
    exit 1
fi

if [ "$STATUS" != "200" ]; then
    echo "FAIL: HTTP listener returned $STATUS"
    exit 1
fi

echo "PASS: HTTP listener"

# Test Redis connectivity
if ! PONG=$(redis_cmd PING); then
    echo "FAIL: could not reach Redis at $REDIS_HOST:$REDIS_PORT. Start the port-forward: kubectl port-forward svc/envoy-service 8080:80 6379:6379" >&2
    exit 1
fi

if [ "$PONG" != "PONG" ]; then
    echo "FAIL: Redis connectivity"
    exit 1
fi

echo "PASS: Redis PING"

# Test Redis write operation
if ! RESULT=$(redis_cmd SET "$TEST_KEY" "envoy" EX 60); then
    echo "FAIL: Redis SET command failed" >&2
    exit 1
fi

if [ "$RESULT" != "OK" ]; then
    echo "FAIL: Redis SET"
    exit 1
fi

echo "PASS: Redis SET"

# Test Redis read operation
if ! VALUE=$(redis_cmd GET "$TEST_KEY"); then
    echo "FAIL: Redis GET command failed" >&2
    exit 1
fi

if [ "$VALUE" != "envoy" ]; then
    echo "FAIL: Redis GET"
    exit 1
fi

echo "PASS: Redis GET"

echo "All Lab 04 smoke tests passed!"
