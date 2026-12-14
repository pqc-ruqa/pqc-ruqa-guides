#!/bin/bash
# Lab only: creates a throw-away CA hierarchy and a server certificate for example.com.
# Output goes to a directory given as $1 (default /etc/nginx/tls). Never reuse these keys.
set -euo pipefail
OPENSSL="${OPENSSL:-openssl}"
OUT="${1:-/etc/nginx/tls}"
mkdir -p "$OUT" && cd "$OUT"

# Root CA (ECDSA P-256)
"$OPENSSL" ecparam -name prime256v1 -genkey -noout -out root.key
"$OPENSSL" req -new -x509 -key root.key -sha256 -days 30 -subj "/O=Example Lab/CN=Example Lab Root CA" \
  -addext "basicConstraints=critical,CA:TRUE" -addext "keyUsage=critical,keyCertSign,cRLSign" -out root.pem

# Intermediate CA
"$OPENSSL" ecparam -name prime256v1 -genkey -noout -out inter.key
"$OPENSSL" req -new -key inter.key -subj "/O=Example Lab/CN=Example Lab Issuing CA" -out inter.csr
printf 'basicConstraints=critical,CA:TRUE,pathlen:0\nkeyUsage=critical,keyCertSign,cRLSign\n' > inter.ext
"$OPENSSL" x509 -req -in inter.csr -CA root.pem -CAkey root.key -CAcreateserial -sha256 -days 30 -extfile inter.ext -out inter.pem

# Server certificate for example.com (ECDSA P-256 = classical signature)
"$OPENSSL" ecparam -name prime256v1 -genkey -noout -out privkey.pem
"$OPENSSL" req -new -key privkey.pem -subj "/CN=example.com" -out server.csr
printf 'basicConstraints=CA:FALSE\nkeyUsage=digitalSignature\nextendedKeyUsage=serverAuth\nsubjectAltName=DNS:example.com\n' > server.ext
"$OPENSSL" x509 -req -in server.csr -CA inter.pem -CAkey inter.key -CAcreateserial -sha256 -days 30 -extfile server.ext -out server.pem

# nginx wants the server certificate first, then the intermediate (not the root)
cat server.pem inter.pem > fullchain.pem
chmod 600 *.key privkey.pem
echo "certs written to $OUT"
