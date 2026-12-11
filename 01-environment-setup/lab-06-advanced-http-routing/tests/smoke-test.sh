
#!/usr/bin/env bash

set -euo pipefail

BASE_URL="${BASE_URL:-http://127.0.0.1:8080}"
HOST="gateway.lab.test"

PASSED=0
FAILED=0

TMP_DIR=$(mktemp -d)
trap 'rm -rf "$TMP_DIR"' EXIT

BODY_FILE="$TMP_DIR/body.txt"
HEADER_FILE="$TMP_DIR/headers.txt"

test_route() {
    local name="$1"
    local method="$2"
    local path="$3"
    local expected_status="$4"
    local expected_body="$5"

    shift 5

    local status

    if ! status=$(curl -sS \
        --connect-timeout 3 \
        --max-time 10 \
        -X "$method" \
        -H "Host: $HOST" \
        -D "$HEADER_FILE" \
        -o "$BODY_FILE" \
        -w "%{http_code}" \
        "$@" \
        "${BASE_URL}${path}"); then

        echo "[FAIL] $name - Connection failed"
        FAILED=$((FAILED + 1))
        return
    fi

    if [[ "$status" == "$expected_status" ]] &&
       grep -Fq -- "$expected_body" "$BODY_FILE"; then

        echo "[PASS] $name"
        PASSED=$((PASSED + 1))
    else
        echo "[FAIL] $name"
        echo "Expected status: $expected_status"
        echo "Actual status: $status"
        echo "Expected body: $expected_body"
        cat "$BODY_FILE"
        FAILED=$((FAILED + 1))
    fi
}

echo "Running Lab 06 smoke tests..."
echo

test_route "Default route" \
    GET "/" 200 "WEB APPLICATION"

test_route "Exact health path" \
    GET "/health" 200 "ENVOY HEALTHY"

test_route "Exact path negative" \
    GET "/health/" 200 "WEB APPLICATION"

test_route "API root" \
    GET "/api" 200 "API APPLICATION"

test_route "API prefix" \
    GET "/api/users" 200 "API APPLICATION"

test_route "Prefix rewrite" \
    GET "/api/users" 200 "URI: /users"

test_route "Query preserved during rewrite" \
    GET "/api/users?id=5" 200 "URI: /users?id=5"

test_route "Prefix boundary" \
    GET "/apix" 200 "WEB APPLICATION"

test_route "Admin separated prefix" \
    GET "/admin/dashboard" 200 "ADMIN APPLICATION"

test_route "Admin prefix negative" \
    GET "/administrator" 200 "WEB APPLICATION"

test_route "Regex valid product" \
    GET "/products/123" 200 "API APPLICATION"

test_route "Regex invalid product" \
    GET "/products/abc" 200 "WEB APPLICATION"

test_route "Header routing" \
    GET "/header-test" 200 "ADMIN APPLICATION" \
    -H "x-environment: admin"

test_route "Header missing" \
    GET "/header-test" 200 "WEB APPLICATION"

test_route "POST method routing" \
    POST "/submit" 200 "API APPLICATION"

test_route "GET method routing" \
    GET "/submit" 200 "WEB APPLICATION"

test_route "Query parameter v2" \
    GET "/version?version=v2" 200 "API APPLICATION"

test_route "Query parameter v1" \
    GET "/version?version=v1" 200 "WEB APPLICATION"

test_route "Multiple conditions matched" \
    GET "/debug?enabled=true" 200 "ADMIN APPLICATION" \
    -H "x-environment: admin"

test_route "Multiple conditions failed" \
    GET "/debug?enabled=false" 200 "WEB APPLICATION" \
    -H "x-environment: admin"

test_route "Host rewriting" \
    GET "/host-test" 200 "HOST: api.internal.lab.test"

# Redirect test
if STATUS=$(curl -sS \
    --connect-timeout 3 \
    --max-time 10 \
    -H "Host: $HOST" \
    -D "$HEADER_FILE" \
    -o /dev/null \
    -w "%{http_code}" \
    "${BASE_URL}/old-home"); then

    if [[ "$STATUS" == "301" ]] &&
       grep -Eiq '^location: http://gateway\.lab\.test(:8080)?/[[:space:]]*$' \
       "$HEADER_FILE"; then

        echo "[PASS] HTTP redirect"
        PASSED=$((PASSED + 1))
    else
        echo "[FAIL] HTTP redirect"
        FAILED=$((FAILED + 1))
    fi
else
    echo "[FAIL] HTTP redirect - Connection failed"
    FAILED=$((FAILED + 1))
fi

echo
echo "=============================="
echo "Passed: $PASSED"
echo "Failed: $FAILED"
echo "=============================="

if [[ "$FAILED" -gt 0 ]]; then
    exit 1
fi

exit 0
