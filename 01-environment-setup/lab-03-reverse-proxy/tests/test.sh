
#!/bin/sh

set -eu

BASE_URL="${BASE_URL:-http://localhost:8080}"

check_status() {
    path="$1"
    expected="$2"

    if ! actual=$(curl -sS \
        --max-time 10 \
        -o /dev/null \
        -w "%{http_code}" \
        "${BASE_URL}${path}"); then
        echo "FAIL: could not reach ${BASE_URL}${path}. Start the Envoy port-forward with: kubectl port-forward -n envoy-labs svc/envoy-service 8080:80" >&2
        exit 1
    fi

    if [ "$actual" = "$expected" ]; then
        echo "PASS: $path returned $actual"
    else
        echo "FAIL: $path expected $expected, got $actual"
        exit 1
    fi
}

echo "Running Envoy smoke tests..."

check_status "/" "200"
check_status "/health" "200"
check_status "/unknown" "404"

echo "All smoke tests passed!"
