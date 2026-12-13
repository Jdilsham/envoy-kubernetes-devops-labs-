
#!/usr/bin/env bash
set -euo pipefail

BASE_URL="${BASE_URL:-http://127.0.0.1:8080}"
ADMIN_URL="${ADMIN_URL:-http://127.0.0.1:9901}"
NAMESPACE="envoy-labs"
HOST="cb.lab.test"

PASSED=0
FAILED=0

SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)

set_pressure() {
    kubectl -n "$NAMESPACE" patch \
        configmap overload-pressure \
        --type merge \
        -p "{\"data\":{\"pressure\":\"$1\"}}" \
        >/dev/null
}

cleanup() {
    set_pressure 0.0 || true
}

trap cleanup EXIT

pass() {
    echo "[PASS] $1"
    PASSED=$((PASSED + 1))
}

fail() {
    echo "[FAIL] $1"
    FAILED=$((FAILED + 1))
}

metric() {
    curl -fsS --max-time 5 "$ADMIN_URL/stats" |
        awk -v key="$1:" '$1 == key {print $2}'
}

wait_metric() {
    local name="$1"
    local expected="$2"
    local timeout="$3"
    local elapsed=0

    while (( elapsed < timeout )); do

        if [[ "$(metric "$name" || true)" == "$expected" ]]; then
            return 0
        fi

        sleep 2
        elapsed=$((elapsed + 2))

    done

    return 1
}

status() {
    curl -sS \
        --max-time 20 \
        -H "Host: $HOST" \
        -o /dev/null \
        -w '%{http_code}' \
        "$BASE_URL$1"
}

echo "=== Lab 10 Smoke Tests ==="

set_pressure 0.0

ACTION="overload.envoy.overload_actions.stop_accepting_requests.active"

if ! wait_metric "$ACTION" 0 240; then
    echo "Overload Manager is not ready"
    exit 1
fi

# Test 1: Envoy readiness

if curl -fsS "$ADMIN_URL/ready" >/dev/null; then
    pass "Envoy readiness"
else
    fail "Envoy readiness"
fi

# Test 2: Normal request

if [[ "$(status /)" == "200" ]]; then
    pass "Normal request succeeds"
else
    fail "Normal request"
fi

# Test 3: Slow request

if [[ "$(status /slow)" == "200" ]]; then
    pass "Slow request succeeds"
else
    fail "Slow request"
fi

# Test 4: Backend failure

if [[ "$(status /fail)" == "503" ]]; then
    pass "Backend failure returns 503"
else
    fail "Backend failure"
fi

# Test 5: Concurrent request overflow

BEFORE=$(metric \
    cluster.cb_cluster.upstream_rq_pending_overflow)

RESULT=$(python3 "$SCRIPT_DIR/load-test.py" \
    --url "$BASE_URL/slow" \
    --requests 30 \
    --concurrency 30)

echo "$RESULT"

if grep -Eq '^Status 503: [1-9][0-9]*$' <<< "$RESULT" &&
   grep -Eq '^Status 200: [1-9][0-9]*$' <<< "$RESULT"; then

    pass "Concurrent overflow detected"
else
    fail "Expected successful and rejected requests"
fi

# Test 6: Overflow counter increased

AFTER=$(metric \
    cluster.cb_cluster.upstream_rq_pending_overflow)

if (( ${AFTER:-0} > ${BEFORE:-0} )); then
    pass "Overflow metric increased"
else
    fail "Overflow metric did not increase"
fi

# Test 7: Circuit breaker recovery

if [[ "$(status /)" == "200" ]]; then
    pass "Circuit breaker recovered"
else
    fail "Circuit breaker recovery"
fi

# Test 8: High priority route

if [[ "$(status /critical)" == "200" ]]; then
    pass "High priority request succeeds"
else
    fail "High priority request"
fi

# Test 9: Retry attempts

RETRY_BEFORE=$(metric \
    cluster.cb_cluster.upstream_rq_retry)

status /retry >/dev/null

RETRY_AFTER=$(metric \
    cluster.cb_cluster.upstream_rq_retry)

if (( ${RETRY_AFTER:-0} > ${RETRY_BEFORE:-0} )); then
    pass "Retry attempts observed"
else
    fail "No retry attempts observed"
fi

# Test 10: Overload action activation

set_pressure 0.98

if wait_metric "$ACTION" 1 240; then
    pass "Overload action activated"
else
    fail "Overload action activation"
fi

# Test 11: Overload rejection

if [[ "$(status /)" == "503" ]]; then
    pass "Overload Manager rejects requests"
else
    fail "Expected overload rejection"
fi

# Test 12: Overload recovery

set_pressure 0.0

if wait_metric "$ACTION" 0 240 &&
   [[ "$(status /)" == "200" ]]; then

    pass "Overload Manager recovered"
else
    fail "Overload recovery"
fi

# Test 13: Unknown hostname

UNKNOWN=$(curl -sS \
    -o /dev/null \
    -w '%{http_code}' \
    -H "Host: unknown.lab.test" \
    "$BASE_URL/")

if [[ "$UNKNOWN" == "404" ]]; then
    pass "Unknown hostname rejected"
else
    fail "Unknown hostname"
fi

echo
echo "=============================="
echo "Passed: $PASSED"
echo "Failed: $FAILED"
echo "=============================="

if (( FAILED > 0 )); then
    exit 1
fi

exit 0
