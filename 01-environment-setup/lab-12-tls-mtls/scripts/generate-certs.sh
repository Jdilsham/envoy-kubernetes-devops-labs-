
#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

mkdir -p "$ROOT_DIR/certs"
cd "$ROOT_DIR/certs"

umask 077

if [[ -e ca.key || -e ca.crt ]]; then
    echo "CA already exists. Refusing to overwrite certificates."
    exit 1
fi

openssl genrsa -out ca.key 4096

openssl req -x509 -new \
    -key ca.key \
    -sha256 \
    -days 365 \
    -subj "/CN=Envoy Lab Root CA" \
    -addext "basicConstraints=critical,CA:TRUE" \
    -addext "keyUsage=critical,keyCertSign,cRLSign" \
    -out ca.crt

generate_cert() {
    local name="$1"
    local cn="$2"
    local usage="$3"
    local san="$4"

    openssl genrsa -out "$name.key" 2048

    openssl req -new \
        -key "$name.key" \
        -subj "/CN=$cn" \
        -out "$name.csr"

    cat > "$name.ext" <<EOF
basicConstraints=critical,CA:FALSE
keyUsage=critical,digitalSignature
extendedKeyUsage=$usage
subjectAltName=$san
EOF

    openssl x509 -req \
        -in "$name.csr" \
        -CA ca.crt \
        -CAkey ca.key \
        -CAcreateserial \
        -out "$name.crt" \
        -days 90 \
        -sha256 \
        -extfile "$name.ext"

    openssl verify -CAfile ca.crt "$name.crt"
}

generate_cert \
    envoy \
    secure.lab.test \
    serverAuth \
    "DNS:secure.lab.test,DNS:mtls.lab.test"

generate_cert \
    backend \
    tls-backend-service.envoy-labs.svc.cluster.local \
    serverAuth \
    "DNS:tls-backend-service.envoy-labs.svc.cluster.local,DNS:tls-backend-service"

generate_cert \
    client \
    lab-client \
    clientAuth \
    "URI:spiffe://envoy-labs/client"

generate_cert \
    envoy-client \
    envoy-upstream-client \
    clientAuth \
    "URI:spiffe://envoy-labs/envoy"

echo "Certificate generation completed."
