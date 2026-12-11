
#!/usr/bin/env bash

set -euo pipefail

BASE_URL="${BASE_URL:-http://127.0.0.1:8080}"

PASSED=0
FAILED=0

TMP_DIR=$(mktemp -d)
trap 'rm -rf "$TMP_DIR"' EXIT

BODY_FILE="$TMP_DIR/response.txt"

test_route() {
    local host="$1"
    local path="$2"
    local expected_status="$3"
    local expected_body="$4"

    local status
    local body

    if ! status=$(curl -sS \
        --connect-timeout 3 \
        --max-time 10 \
        -o "$BODY_FILE" \
        -w "%{http_code}" \
        -H "Host: $host" \
        "${BASE_URL}${path}"); then

        echo "[FAIL] $host$path - Connection failed"
        FAILED=$((FAILED + 1))
        return
    fi

    body=$(cat "$BODY_FILE")

    if [[ "$status" == "$expected_status" ]] &&
       [[ "$body" == "$expected_body" ]]; then

        echo "[PASS] $host$path -> $status"
        PASSED=$((PASSED + 1))
    else
        echo "[FAIL] $host$path"
        echo "  Expected: $expected_status | $expected_body"
        echo "  Actual:   $status | $body"
        FAILED=$((FAILED + 1))
    fi
}

echo "Running Lab 05 smoke tests..."
echo "Base URL: $BASE_URL"
echo

# Exact domain tests
test_route "web.lab.test" "/" 200 "WEB APPLICATION"
test_route "api.lab.test" "/" 200 "API APPLICATION"
test_route "admin.lab.test" "/" 200 "ADMIN APPLICATION"

# Wildcard tests
test_route "shop.lab.test" "/" 200 "WEB APPLICATION"
test_route "api.example.com" "/" 200 "API APPLICATION"

# Domain precedence tests
test_route "api.stage.lab.test" "/" 200 "WEB APPLICATION"
test_route "app.dev.lab.test" "/" 200 "ADMIN APPLICATION"

# Fallback test
test_route "unknown.example.com" "/" 404 "UNKNOWN HOST"

# Path routing tests
test_route "web.lab.test" "/health" 200 "ENVOY HEALTHY"
test_route "web.lab.test" "/api/" 200 "API APPLICATION"

# Host port normalization test
test_route "web.lab.test:8080" "/" 200 "WEB APPLICATION"

echo
echo "=============================="
echo "Passed: $PASSED"
echo "Failed: $FAILED"
echo "=============================="

if [[ "$FAILED" -gt 0 ]]; then
    exit 1
fi

exit 0
