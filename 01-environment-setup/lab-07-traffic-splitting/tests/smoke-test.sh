
#!/usr/bin/env bash
set -euo pipefail

BASE_URL="${BASE_URL:-http://127.0.0.1:8080}"
ADMIN_URL="${ADMIN_URL:-http://127.0.0.1:9901}"
HOST="release.lab.test"
NAMESPACE="envoy-labs"
REQUESTS=300

PASSED=0
FAILED=0

declare -A COUNTS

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
        "$@"
}

check_body() {
    local name="$1"
    local path="$2"
    local expected="$3"

    shift 3

    local body

    if body=$(request "$@" "${BASE_URL}${path}") &&
       grep -Fxq -- "$expected" <<< "$body"; then
        pass "$name"
    else
        fail "$name"
    fi
}

collect_distribution() {
    local path="$1"
    local count="$2"
    local body
    local version

    COUNTS=([v1]=0 [v2]=0 [v3]=0)

    for ((i=1; i<=count; i++)); do
        if ! body=$(request "${BASE_URL}${path}"); then
            echo "Request failed: $path" >&2
            return 1
        fi

        version="${body%%$'\n'*}"

        case "$version" in
            "APP V1")
                COUNTS[v1]=$((COUNTS[v1] + 1))
                ;;
            "APP V2")
                COUNTS[v2]=$((COUNTS[v2] + 1))
                ;;
            "APP V3")
                COUNTS[v3]=$((COUNTS[v3] + 1))
                ;;
            *)
                echo "Unexpected response: $version" >&2
                return 1
                ;;
        esac
    done

    echo "V1: ${COUNTS[v1]}"
    echo "V2: ${COUNTS[v2]}"
    echo "V3: ${COUNTS[v3]}"
}

check_range() {
    local name="$1"
    local actual="$2"
    local minimum="$3"
    local maximum="$4"

    if (( actual >= minimum && actual <= maximum )); then
        pass "$name ($actual)"
    else
        fail "$name: expected $minimum-$maximum, got $actual"
    fi
}

reset_runtime() {
    curl -fsS -X POST \
        "${ADMIN_URL}/runtime_modify?routing.fraction.v1=&mirroring.full=&mirroring.sample=&routing.blue_green.app_v1_cluster=&routing.blue_green.app_v2_cluster=" \
        > /dev/null
}

echo "Resetting Lab 07 runtime overrides..."

if ! reset_runtime; then
    echo "Cannot access Envoy admin interface."
    exit 1
fi

trap 'reset_runtime || true' EXIT

echo
echo "=== Deterministic tests ==="

check_body "Health check" \
    "/health" "ENVOY HEALTHY"

check_body "Default stable route" \
    "/" "APP V1"

check_body "A/B group A" \
    "/ab-test" "APP V1" \
    -H "x-experiment-group: A"

check_body "A/B group B" \
    "/ab-test" "APP V2" \
    -H "x-experiment-group: B"

check_body "Mirror primary response" \
    "/mirror" "APP V1"

check_body "Sample mirror primary response" \
    "/mirror-sample" "APP V1"

check_body "Blue-green initial state" \
    "/blue-green" "APP V1"

echo
echo "=== Runtime fraction: 70/30 ==="

if collect_distribution "/fraction" "$REQUESTS"; then
    check_range "Fraction V1" "${COUNTS[v1]}" 180 240
    check_range "Fraction V2" "${COUNTS[v2]}" 60 120
    check_range "Fraction excludes V3" "${COUNTS[v3]}" 0 0
else
    fail "Fraction traffic collection"
fi

echo
echo "=== Weighted clusters: 50/30/20 ==="

if collect_distribution "/weighted" "$REQUESTS"; then
    check_range "Weighted V1" "${COUNTS[v1]}" 120 180
    check_range "Weighted V2" "${COUNTS[v2]}" 60 120
    check_range "Weighted V3" "${COUNTS[v3]}" 30 90
else
    fail "Weighted traffic collection"
fi

echo
echo "=== Canary deployment: 90/10 ==="

if collect_distribution "/canary" "$REQUESTS"; then
    check_range "Canary V1" "${COUNTS[v1]}" 250 290
    check_range "Canary V2" "${COUNTS[v2]}" 10 50
    check_range "Canary excludes V3" "${COUNTS[v3]}" 0 0
else
    fail "Canary traffic collection"
fi

echo
echo "=== Verify actual mirrored traffic ==="

RUN_ID="smoke-$(date +%s)-$$"

if request "${BASE_URL}/mirror?run=${RUN_ID}" > /dev/null; then
    MIRROR_FOUND=0

    for ((i=1; i<=10; i++)); do
        if kubectl -n "$NAMESPACE" logs deployment/app-v3 |
           grep -F "/mirror?run=${RUN_ID}" > /dev/null; then
            MIRROR_FOUND=1
            break
        fi

        sleep 1
    done

    if (( MIRROR_FOUND == 1 )); then
        pass "Shadow backend received mirrored request"
    else
        fail "Mirrored request not found in shadow logs"
    fi
else
    fail "Mirror request failed"
fi

echo
echo "=== Runtime blue-green switching ==="

if curl -fsS -X POST \
    "${ADMIN_URL}/runtime_modify?routing.blue_green.app_v1_cluster=0&routing.blue_green.app_v2_cluster=100" \
    > /dev/null; then

    check_body "Switch to green" \
        "/blue-green" "APP V2"
else
    fail "Green runtime update"
fi

if curl -fsS -X POST \
    "${ADMIN_URL}/runtime_modify?routing.blue_green.app_v1_cluster=100&routing.blue_green.app_v2_cluster=0" \
    > /dev/null; then

    check_body "Rollback to blue" \
        "/blue-green" "APP V1"
else
    fail "Blue runtime update"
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
