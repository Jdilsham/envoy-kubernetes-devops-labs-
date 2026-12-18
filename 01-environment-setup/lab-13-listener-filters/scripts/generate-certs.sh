
#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

CA_DIR="$ROOT_DIR/../lab-12-tls-mtls/certs"

mkdir -p "$ROOT_DIR/certs"

cd "$ROOT_DIR/certs"

umask 077

cp "$CA_DIR/ca.crt" .

generate_certificate() {
    local name="$1"
    local domain="$2"

    openssl genrsa -out "$name.key" 2048

    openssl req -new \
        -key "$name.key" \
        -subj "/CN=$domain" \
        -out "$name.csr"

    cat > "$name.ext" <<EOF
basicConstraints=critical,CA:FALSE
keyUsage=critical,digitalSignature
extendedKeyUsage=serverAuth
subjectAltName=DNS:$domain
EOF

    openssl x509 -req \
        -in "$name.csr" \
        -CA "$CA_DIR/ca.crt" \
        -CAkey "$CA_DIR/ca.key" \
        -set_serial "0x$(openssl rand -hex 16)" \
        -out "$name.crt" \
        -days 90 \
        -sha256 \
        -extfile "$name.ext"

    openssl verify \
        -CAfile ca.crt \
        "$name.crt"
}

generate_certificate api api.lab.test
generate_certificate web web.lab.test

echo "Certificates generated successfully."
