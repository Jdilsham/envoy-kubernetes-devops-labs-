
#!/usr/bin/env bash
set -euo pipefail

BASE_URL="${BASE_URL:-http://127.0.0.1:8080}"
ADMIN_URL="${ADMIN_URL:-http://127.0.0.1:9901}"
HOST="rate.lab.test"

PASSED=0
FAILED=0

RUN_ID="$(date +%s)-$$"

pass() {
    echo "[PASS] $1"
    PASSED=$((PASSED + 1))
}

fail() {
    echo "[FAIL] $1"
    FAILED=$((FAILED + 1))
}

reset_runtime() {
    curl -fsS -X POST \
        "$ADMIN_URL/runtime_modify?local_rate_limit_enabled=&local_rate_limit_enforced=" \
        >/dev/null
}

trap 'reset_runtime || true' EXIT

status() {
    local path="$1"
    shift

    curl -sS \
        --connect-timeout 3 \
        --max-time 10 \
        -o /dev/null \
        -w '%{http_code}' \
        -H "Host: $HOST" \
        "$@" \
        "$BASE_URL$path"
}

check_status() {
    local name="$1"
    local expected="$2"
    local path="$3"
    shift 3

    local actual

    actual=$(status "$path" "$@")

    if [[ "$actual" == "$expected" ]]; then
        pass "$name"
    else
        fail "$name: expected=$expected actual=$actual"
    fi
}

check_quota() {
    local name="$1"
    local path="$2"
    local count="$3"
    local expected_ok="$4"
    local expected_limited="$5"

    shift 5

    local ok=0
    local limited=0
    local other=0
    local code

    for ((i=0; i<count; i++)); do

        code=$(status "$path" "$@")

        case "$code" in
            200)
                ok=$((ok + 1))
                ;;
            429)
                limited=$((limited + 1))
                ;;
            *)
                other=$((other + 1))
                ;;
        esac

    done

    echo "$name: 200=$ok 429=$limited other=$other"

    if (( ok == expected_ok &&
          limited == expected_limited &&
          other == 0 )); then

        pass "$name"
    else
        fail "$name"
    fi
}

avoid_minute_boundary() {
    local seconds

    seconds=$((10#$(date +%S)))

    if (( seconds >= 45 )); then
        sleep "$((61 - seconds))"
    fi
}

echo "=== Lab 11 Smoke Tests ==="

reset_runtime

# Test 1: Envoy readiness

if curl -fsS "$ADMIN_URL/ready" >/dev/null; then
    pass "Envoy readiness"
else
    fail "Envoy readiness"
fi

# Test 2: Health route

check_status "Health endpoint" 200 /health

# Test 3: Unlimited default route

check_quota "Default route" / 10 10 0

# Test 4: Local token bucket

sleep 11

LOCAL_OK=0
LOCAL_LIMITED=0
LOCAL_OTHER=0

for ((i=0; i<20; i++)); do

    CODE=$(status /local)

    case "$CODE" in
        200)
            LOCAL_OK=$((LOCAL_OK + 1))
            ;;
        429)
            LOCAL_LIMITED=$((LOCAL_LIMITED + 1))
            ;;
        *)
            LOCAL_OTHER=$((LOCAL_OTHER + 1))
            ;;
    esac

done

if (( LOCAL_OK > 0 &&
      LOCAL_LIMITED > 0 &&
      LOCAL_OTHER == 0 )); then

    pass "Local rate limiting"
else
    fail "Local rate limiting"
fi

# Test 5: Token refill

sleep 11

check_status "Local bucket refill" 200 /local

# Test 6: Enforcement disabled

curl -fsS -X POST \
    "$ADMIN_URL/runtime_modify?local_rate_limit_enforced=0" \
    >/dev/null

check_quota "Local dry-run mode" /local 15 15 0

reset_runtime

# Test 7: Evaluation disabled

curl -fsS -X POST \
    "$ADMIN_URL/runtime_modify?local_rate_limit_enabled=0" \
    >/dev/null

check_quota "Local filter disabled" /local 15 15 0

reset_runtime

# Test 8: Client Alice quota

avoid_minute_boundary

check_quota \
    "Alice quota" \
    /client 7 5 2 \
    -H "X-Client-ID: alice-$RUN_ID"

# Test 9: Client Bob quota

avoid_minute_boundary

check_quota \
    "Bob independent quota" \
    /client 7 5 2 \
    -H "X-Client-ID: bob-$RUN_ID"

# Test 10: Nested login descriptor

avoid_minute_boundary

check_quota \
    "Login quota" \
    /login 5 3 2 \
    -H "X-Client-ID: login-$RUN_ID"

# Test 11: Missing client header behaviour

check_status "Missing header lab behaviour" 200 /client

# Test 12: Rate limit response header

avoid_minute_boundary

CLIENT="header-$RUN_ID"

for ((i=0; i<5; i++)); do
    status /client \
        -H "X-Client-ID: $CLIENT" \
        >/dev/null
done

HEADERS=$(curl -sS \
    -D - \
    -o /dev/null \
    -H "Host: $HOST" \
    -H "X-Client-ID: $CLIENT" \
    "$BASE_URL/client")

if grep -Eiq '^x-envoy-ratelimited:[[:space:]]*true' \
    <<< "$HEADERS"; then

    pass "Rate limit response header"
else
    fail "Rate limit response header"
fi

# Test 13: Unknown hostname

UNKNOWN=$(curl -sS \
    -o /dev/null \
    -w '%{http_code}' \
    -H "Host: unknown.lab.test" \
    "$BASE_URL/")

if [[ "$UNKNOWN" == "404" ]]; then
    pass "Unknown hostname"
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
