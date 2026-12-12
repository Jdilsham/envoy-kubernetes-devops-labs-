
#!/usr/bin/env bash
set -euo pipefail

BASE_URL="${BASE_URL:-http://127.0.0.1:8080}"
ADMIN_URL="${ADMIN_URL:-http://127.0.0.1:9901}"
HOST="resilience.lab.test"

PASSED=0
FAILED=0

TMP_DIR=$(mktemp -d)
trap 'rm -rf "$TMP_DIR"' EXIT

pass() {
    echo "[PASS] $1"
    PASSED=$((PASSED + 1))
}

fail() {
    echo "[FAIL] $1"
    FAILED=$((FAILED + 1))
}

check_response() {
    local name="$1"
    local path="$2"
    local expected_status="$3"
    local expected_attempts="$4"
    local expected_body="$5"

    local status
    local attempts

    if ! status=$(curl -sS \
        --connect-timeout 3 \
        --max-time 15 \
        -H "Host: $HOST" \
        -D "$TMP_DIR/headers" \
        -o "$TMP_DIR/body" \
        -w '%{http_code}' \
        "${BASE_URL}${path}"); then

        fail "$name: curl failed"
        return
    fi

    attempts=$(awk '
        tolower($1) == "x-envoy-attempt-count:" {
            gsub("\r", "", $2)
            print $2
        }
    ' "$TMP_DIR/headers")

    if [[ "$status" != "$expected_status" ]]; then
        fail "$name: expected HTTP $expected_status, got $status"
        return
    fi

    if [[ "$expected_attempts" != "-" &&
          "$attempts" != "$expected_attempts" ]]; then
        fail "$name: expected $expected_attempts attempts, got $attempts"
        return
    fi

    if [[ "$expected_body" != "-" ]] &&
       ! grep -Fq "$expected_body" "$TMP_DIR/body"; then

        fail "$name: unexpected response body"
        return
    fi

    pass "$name"
}

echo "=== Lab 08 Resilience Smoke Tests ==="

check_response \
    "Envoy health" \
    "/health" 200 - "ENVOY HEALTHY"

check_response \
    "Normal request" \
    "/" 200 1 "NORMAL RESPONSE"

check_response \
    "Route timeout" \
    "/slow" 504 - "-"

check_response \
    "Successful retry" \
    "/flaky" 200 2 "RECOVERED"

check_response \
    "Per-try timeout recovery" \
    "/slow-retry" 200 2 "RECOVERED"

check_response \
    "Retry exhaustion" \
    "/fail" 503 3 "SERVICE UNAVAILABLE"

check_response \
    "Failure without retry" \
    "/no-retry" 503 1 "SERVICE UNAVAILABLE"

check_response \
    "Non-retryable HTTP 400" \
    "/bad-request" 400 1 "BAD REQUEST"

echo
echo "=== Stream idle timeout ==="

CURL_EXIT=0

curl -sS \
    --connect-timeout 3 \
    --max-time 8 \
    -H "Host: $HOST" \
    "${BASE_URL}/idle" \
    > "$TMP_DIR/idle-body" \
    2> "$TMP_DIR/idle-error" || CURL_EXIT=$?

if (( CURL_EXIT != 0 && CURL_EXIT != 28 )) &&
   grep -Fxq "START" "$TMP_DIR/idle-body" &&
   ! grep -Fq "FINISH" "$TMP_DIR/idle-body"; then

    pass "Idle stream terminated"
else
    fail "Unexpected idle stream behaviour"
fi

echo
echo "=== Unknown hostname ==="

if STATUS=$(curl -sS \
    --max-time 10 \
    -o /dev/null \
    -w '%{http_code}' \
    -H "Host: unknown.lab.test" \
    "$BASE_URL/") &&
    [[ "$STATUS" == "404" ]]; then

    pass "Unknown hostname"
else
    fail "Unknown hostname"
fi

echo
echo "=== Monitoring ==="

if curl -fsS --max-time 5 \
    "${ADMIN_URL}/ready" > /dev/null; then

    pass "Envoy admin readiness"
else
    fail "Envoy admin readiness"
fi

if curl -fsS --max-time 5 \
    "${ADMIN_URL}/stats" > "$TMP_DIR/stats" &&
    grep -q "upstream_rq_retry" "$TMP_DIR/stats"; then

    pass "Retry metrics available"
else
    fail "Retry metrics unavailable"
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
