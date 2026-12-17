
#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

CERT_DIR="$ROOT_DIR/certs"

HTTP_PORT="${HTTP_PORT:-8080}"
HTTPS_PORT="${HTTPS_PORT:-8443}"
MTLS_PORT="${MTLS_PORT:-9443}"
ADMIN_PORT="${ADMIN_PORT:-9901}"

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

check_tls_failure() {
    local name="$1"
    shift

    local rc=0

    curl -sS \
        --connect-timeout 3 \
        --max-time 10 \
        -o /dev/null \
        "$@" 2>/dev/null || rc=$?

    case "$rc" in
        35|56|60|55|52)
            pass "$name"
            ;;
        *)
            fail "$name: unexpected curl exit code $rc"
            ;;
    esac
}

HTTPS_ARGS=(
    --cacert "$CERT_DIR/ca.crt"
    --resolve "secure.lab.test:$HTTPS_PORT:127.0.0.1"
)

MTLS_ARGS=(
    --cacert "$CERT_DIR/ca.crt"
    --resolve "mtls.lab.test:$MTLS_PORT:127.0.0.1"
)

CLIENT_ARGS=(
    --cert "$CERT_DIR/client.crt"
    --key "$CERT_DIR/client.key"
)

echo "=== Lab 12 TLS Smoke Tests ==="

# Test 01 - Envoy readiness

check_body \
    "Envoy readiness" \
    "LIVE" \
    "http://127.0.0.1:$ADMIN_PORT/ready"

# Test 02 - Plain HTTP

check_body \
    "Plain HTTP" \
    "HTTP BACKEND" \
    "http://127.0.0.1:$HTTP_PORT/"

# Test 03 - Downstream TLS

check_body \
    "TLS termination" \
    "HTTP BACKEND" \
    "${HTTPS_ARGS[@]}" \
    "https://secure.lab.test:$HTTPS_PORT/termination"

# Test 04 - Upstream TLS

check_body \
    "TLS origination" \
    "HTTPS BACKEND" \
    "http://127.0.0.1:$HTTP_PORT/origination"

# Test 05 - TLS on both connections

check_body \
    "TLS on both connections" \
    "HTTPS BACKEND" \
    "${HTTPS_ARGS[@]}" \
    "https://secure.lab.test:$HTTPS_PORT/encrypted"

# Test 06 - Incorrect SNI

check_tls_failure \
    "Incorrect SNI rejected" \
    --cacert "$CERT_DIR/ca.crt" \
    --resolve "wrong.lab.test:$HTTPS_PORT:127.0.0.1" \
    "https://wrong.lab.test:$HTTPS_PORT/"

# Test 07 - TLS 1.2

check_body \
    "TLS 1.2 supported" \
    "HTTP BACKEND" \
    --tlsv1.2 \
    --tls-max 1.2 \
    "${HTTPS_ARGS[@]}" \
    "https://secure.lab.test:$HTTPS_PORT/termination"

# Test 08 - TLS 1.3

check_body \
    "TLS 1.3 supported" \
    "HTTP BACKEND" \
    --tlsv1.3 \
    --tls-max 1.3 \
    "${HTTPS_ARGS[@]}" \
    "https://secure.lab.test:$HTTPS_PORT/termination"

# Test 09 - Missing client certificate

check_tls_failure \
    "Missing client certificate rejected" \
    "${MTLS_ARGS[@]}" \
    "https://mtls.lab.test:$MTLS_PORT/"

# Test 10 - Valid client certificate

check_body \
    "Downstream mTLS" \
    "HTTP BACKEND" \
    "${MTLS_ARGS[@]}" \
    "${CLIENT_ARGS[@]}" \
    "https://mtls.lab.test:$MTLS_PORT/"

# Test 11 - Wrong client identity

check_tls_failure \
    "Incorrect client SAN rejected" \
    "${MTLS_ARGS[@]}" \
    --cert "$CERT_DIR/envoy-client.crt" \
    --key "$CERT_DIR/envoy-client.key" \
    "https://mtls.lab.test:$MTLS_PORT/"

# Test 12 - Upstream mTLS

check_body \
    "Upstream mTLS" \
    "VERIFY: SUCCESS" \
    "${HTTPS_ARGS[@]}" \
    "https://secure.lab.test:$HTTPS_PORT/upstream-mtls"

# Test 13 - Full mTLS

check_body \
    "Full mTLS" \
    "VERIFY: SUCCESS" \
    "${MTLS_ARGS[@]}" \
    "${CLIENT_ARGS[@]}" \
    "https://mtls.lab.test:$MTLS_PORT/full-mtls"

# Test 14 - Upstream client identity

check_body \
    "Envoy upstream identity" \
    "CLIENT: CN=envoy-upstream-client" \
    "${MTLS_ARGS[@]}" \
    "${CLIENT_ARGS[@]}" \
    "https://mtls.lab.test:$MTLS_PORT/full-mtls"

# Test 15 - Certificate trust chain

if openssl verify \
    -CAfile "$CERT_DIR/ca.crt" \
    "$CERT_DIR/envoy.crt" \
    "$CERT_DIR/backend.crt" \
    "$CERT_DIR/client.crt" \
    "$CERT_DIR/envoy-client.crt" >/dev/null; then

    pass "Certificate trust chain"
else
    fail "Certificate trust chain"
fi

# Test 16 - Certificate validity

if openssl x509 \
    -in "$CERT_DIR/envoy.crt" \
    -checkend 86400 \
    -noout >/dev/null; then

    pass "Envoy certificate validity"
else
    fail "Envoy certificate validity"
fi

echo
echo "=============================="
echo "Passed: $PASSED"
echo "Failed: $FAILED"
echo "=============================="

if (( FAILED > 0 )); then
    exit 1
fi
