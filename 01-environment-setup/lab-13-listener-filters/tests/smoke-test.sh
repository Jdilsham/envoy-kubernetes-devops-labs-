
#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

CA="$ROOT_DIR/certs/ca.crt"

PASSED=0
FAILED=0

pass() {
    echo "[PASS] $1"
    PASSED=$((PASSED + 1))
}

fail() {
    echo "[FAIL] $1"
    FAILED=$((FAILED + 1))
}

check_body() {
    local name="$1"
    local expected="$2"

    shift 2

    local response

    if response=$(curl -fsS \
        --connect-timeout 3 \
        --max-time 10 \
        "$@"); then

        if grep -Fq "$expected" <<< "$response"; then
            pass "$name"
        else
            fail "$name: unexpected response"
        fi
    else
        fail "$name: request failed"
    fi
}

check_failure() {
    local name="$1"

    shift

    local rc=0

    curl -sS \
        --connect-timeout 3 \
        --max-time 5 \
        -o /dev/null \
        "$@" 2>/dev/null || rc=$?

    case "$rc" in
        35|52|55|56)
            pass "$name"
            ;;
        *)
            fail "$name: unexpected exit code $rc"
            ;;
    esac
}

check_fingerprint() {
    local name="$1"
    local domain="$2"
    local certificate="$3"

    local expected
    local actual

    expected=$(openssl x509 \
        -in "$certificate" \
        -noout -fingerprint -sha256)

    if actual=$(timeout 10 openssl s_client \
        -connect 127.0.0.1:8443 \
        -servername "$domain" \
        -CAfile "$CA" \
        -verify_hostname "$domain" \
        -verify_return_error \
        </dev/null 2>/dev/null |
        openssl x509 \
            -noout -fingerprint -sha256); then

        if [[ "$expected" == "$actual" ]]; then
            pass "$name"
        else
            fail "$name: fingerprint mismatch"
        fi
    else
        fail "$name: certificate inspection failed"
    fi
}

echo "=== Lab 13 Smoke Tests ==="

# Test 01
check_body \
    "Envoy readiness" \
    "LIVE" \
    http://localhost:9901/ready

# Test 02
check_body \
    "API TLS passthrough" \
    "API TLS BACKEND" \
    --cacert "$CA" \
    --resolve api.lab.test:8443:127.0.0.1 \
    https://api.lab.test:8443/

# Test 03
check_body \
    "Web TLS passthrough" \
    "WEB TLS BACKEND" \
    --cacert "$CA" \
    --resolve web.lab.test:8443:127.0.0.1 \
    https://web.lab.test:8443/

# Test 04
check_fingerprint \
    "API certificate fingerprint" \
    api.lab.test \
    "$ROOT_DIR/certs/api.crt"

# Test 05
check_fingerprint \
    "Web certificate fingerprint" \
    web.lab.test \
    "$ROOT_DIR/certs/web.crt"

# Test 06
check_failure \
    "Unknown SNI rejected" \
    --cacert "$CA" \
    --resolve unknown.lab.test:8443:127.0.0.1 \
    https://unknown.lab.test:8443/

# Test 07
check_body \
    "SNI takes precedence over HTTP Host" \
    "API TLS BACKEND" \
    --cacert "$CA" \
    --resolve api.lab.test:8443:127.0.0.1 \
    -H "Host: web.lab.test" \
    https://api.lab.test:8443/

# Test 08
check_body \
    "Mixed listener HTTP" \
    "WEB HTTP BACKEND" \
    http://localhost:8080/

# Test 09
check_body \
    "Mixed listener API TLS" \
    "API TLS BACKEND" \
    --cacert "$CA" \
    --resolve api.lab.test:8080:127.0.0.1 \
    https://api.lab.test:8080/

# Test 10
check_body \
    "Mixed listener Web TLS" \
    "WEB TLS BACKEND" \
    --cacert "$CA" \
    --resolve web.lab.test:8080:127.0.0.1 \
    https://web.lab.test:8080/

# Test 11
check_body \
    "HTTP 1.1 Inspector" \
    "HTTP PROTOCOL DETECTED" \
    --http1.1 \
    http://localhost:8081/

# Test 12
check_body \
    "HTTP 1.0 Inspector" \
    "HTTP PROTOCOL DETECTED" \
    --http1.0 \
    http://localhost:8081/

# Test 13
check_body \
    "PROXY protocol accepted" \
    "PROXY PROTOCOL ACCEPTED" \
    --haproxy-protocol \
    http://localhost:8082/

# Test 14
check_failure \
    "Missing PROXY protocol rejected" \
    http://localhost:8082/

# Test 15
check_body \
    "TLS Inspector metrics available" \
    "tls_inspector" \
    http://localhost:9901/stats

# Test 16
check_body \
    "HTTP Inspector metrics available" \
    "http_inspector" \
    http://localhost:9901/stats

echo
echo "=============================="
echo "Passed: $PASSED"
echo "Failed: $FAILED"
echo "=============================="

if (( FAILED > 0 )); then
    exit 1
fi
