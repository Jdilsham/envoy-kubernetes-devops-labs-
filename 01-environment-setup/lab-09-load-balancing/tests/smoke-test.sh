
#!/usr/bin/env bash
set -euo pipefail

BASE_URL="${BASE_URL:-http://127.0.0.1:8080}"
ADMIN_URL="${ADMIN_URL:-http://127.0.0.1:9901}"
NAMESPACE="envoy-labs"
HOST="lb.lab.test"

PASSED=0
FAILED=0

TMP_DIR=$(mktemp -d)

POD=$(kubectl -n "$NAMESPACE" get pods \
    -l app=lb-backend \
    -o jsonpath='{.items[0].metadata.name}')

cleanup() {
    kubectl -n "$NAMESPACE" exec "$POD" -- \
        rm -f /tmp/unhealthy /tmp/failing \
        >/dev/null 2>&1 || true

    rm -rf "$TMP_DIR"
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

request() {
    curl -fsS \
        --connect-timeout 3 \
        --max-time 10 \
        -H "Host: $HOST" \
        "$BASE_URL/"
}

metric() {
    curl -fsS --max-time 5 "$ADMIN_URL/stats" |
        awk -v key="$1:" '
            $1 == key { print $2 }
        '
}

wait_metric() {
    local name="$1"
    local expected="$2"
    local timeout="$3"
    local elapsed=0

    while (( elapsed < timeout )); do

        if [[ "$(metric "$name")" == "$expected" ]]; then
            return 0
        fi

        sleep 2
        elapsed=$((elapsed + 2))

    done

    return 1
}

collect_requests() {
    local count="$1"
    local output="$2"

    : > "$output"

    for ((i=0; i<count; i++)); do
        request >> "$output" || return 1
    done
}

echo "=== Lab 09 Smoke Tests ==="

# Test 1: Envoy readiness

if curl -fsS --max-time 5 \
    "$ADMIN_URL/ready" >/dev/null; then

    pass "Envoy readiness"
else
    fail "Envoy readiness"
fi

# Test 2: Endpoint discovery

if wait_metric \
    cluster.lb_cluster.membership_total 3 30; then

    pass "Three upstream hosts discovered"
else
    fail "Expected three upstream hosts"
fi

# Test 3: Healthy endpoints

if wait_metric \
    cluster.lb_cluster.membership_healthy 3 30; then

    pass "All upstream hosts healthy"
else
    fail "Expected three healthy hosts"
fi

# Test 4: Load distribution

if collect_requests 30 "$TMP_DIR/initial" &&
   [[ "$(sort -u "$TMP_DIR/initial" | wc -l)" -eq 3 ]]; then

    pass "Traffic distributed across three hosts"
else
    fail "Unexpected traffic distribution"
fi

# Test 5: Active health check

kubectl -n "$NAMESPACE" exec "$POD" -- \
    touch /tmp/unhealthy

if wait_metric \
    cluster.lb_cluster.membership_healthy 2 30; then

    pass "Active health check detects failure"
else
    fail "Unhealthy host not detected"
fi

# Test 6: Unhealthy host excluded

if collect_requests 30 "$TMP_DIR/unhealthy" &&
   ! grep -Fxq "$POD" "$TMP_DIR/unhealthy" &&
   [[ "$(sort -u "$TMP_DIR/unhealthy" | wc -l)" -eq 2 ]]; then

    pass "Unhealthy host excluded"
else
    fail "Unhealthy host received traffic"
fi

# Test 7: Active health recovery

kubectl -n "$NAMESPACE" exec "$POD" -- \
    rm -f /tmp/unhealthy

if wait_metric \
    cluster.lb_cluster.membership_healthy 3 30; then

    pass "Backend health recovered"
else
    fail "Backend recovery"
fi

# Test 8: Passive health checking

kubectl -n "$NAMESPACE" exec "$POD" -- \
    touch /tmp/failing

for i in $(seq 1 30); do
    curl -sS \
        --max-time 10 \
        -H "Host: $HOST" \
        -o /dev/null \
        "$BASE_URL/" || true
done

if wait_metric \
    cluster.lb_cluster.outlier_detection.ejections_active \
    1 15; then

    pass "Outlier detection ejected failing host"
else
    fail "Expected one active ejection"
fi

# Test 9: Ejected host excluded

if collect_requests 15 "$TMP_DIR/ejected" &&
   ! grep -Fxq "$POD" "$TMP_DIR/ejected"; then

    pass "Ejected host excluded from traffic"
else
    fail "Ejected host received traffic"
fi

# Test 10: Passive health recovery

kubectl -n "$NAMESPACE" exec "$POD" -- \
    rm -f /tmp/failing

if wait_metric \
    cluster.lb_cluster.outlier_detection.ejections_active \
    0 150; then

    pass "Outlier ejection expired"
else
    fail "Outlier recovery timeout"
fi

# Test 11: Traffic restored

if wait_metric \
    cluster.lb_cluster.membership_healthy 3 30 &&
   collect_requests 30 "$TMP_DIR/recovered" &&
   [[ "$(sort -u "$TMP_DIR/recovered" | wc -l)" -eq 3 ]]; then

    pass "Traffic restored to all hosts"
else
    fail "Traffic not fully restored"
fi

# Test 12: Unknown hostname

STATUS=$(curl -sS \
    --max-time 10 \
    -o /dev/null \
    -w '%{http_code}' \
    -H "Host: unknown.lab.test" \
    "$BASE_URL/")

if [[ "$STATUS" == "404" ]]; then
    pass "Unknown hostname rejected"
else
    fail "Expected HTTP 404"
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
