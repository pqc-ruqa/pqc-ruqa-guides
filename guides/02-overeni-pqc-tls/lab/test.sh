#!/bin/bash
# Lab test for guide 2: local only (127.0.0.1, ephemeral port), no external network.
# Builds a throw-away chain (RSA-3072 root -> ECDSA P-256 intermediate -> ECDSA P-256 leaf for example.com),
# starts openssl s_server with X25519MLKEM768 and checks it with openssl s_client.
set -uo pipefail
OPENSSL="${OPENSSL:-openssl}"
FAIL=0; PASS=0
check() { if grep -qE -- "$2" <<<"$3"; then echo "PASS: $1"; PASS=$((PASS+1)); else echo "FAIL: $1 (expected /$2/)"; FAIL=1; fi; }
W=$(mktemp -d); SRV=""
cleanup() { [ -n "$SRV" ] && kill "$SRV" 2>/dev/null; wait 2>/dev/null; rm -rf "$W"; }
trap cleanup EXIT
cd "$W" || exit 1

echo "=== versions ==="
V=$("$OPENSSL" version); echo "$V"
check "OpenSSL >= 3.5" "OpenSSL (3\.([5-9]|[1-9][0-9])|[4-9])\." "$V"

echo "=== 0. lab chain ==="
{
"$OPENSSL" req -x509 -newkey rsa:3072 -sha256 -days 2 -nodes -keyout root.key -out root.pem -subj "/CN=Lab Root CA" \
  -addext "basicConstraints=critical,CA:TRUE" -addext "keyUsage=critical,keyCertSign,cRLSign"
"$OPENSSL" req -newkey ec -pkeyopt ec_paramgen_curve:prime256v1 -nodes -keyout int.key -out int.csr -subj "/CN=Lab Intermediate CA"
"$OPENSSL" x509 -req -in int.csr -CA root.pem -CAkey root.key -CAcreateserial -sha256 -days 2 -out int.pem \
  -extfile <(printf "basicConstraints=critical,CA:TRUE,pathlen:0\nkeyUsage=critical,keyCertSign,cRLSign\n")
"$OPENSSL" req -newkey ec -pkeyopt ec_paramgen_curve:prime256v1 -nodes -keyout leaf.key -out leaf.csr -subj "/CN=example.com"
"$OPENSSL" x509 -req -in leaf.csr -CA int.pem -CAkey int.key -CAcreateserial -sha256 -days 2 -out leaf.pem \
  -extfile <(printf "subjectAltName=DNS:example.com\nkeyUsage=critical,digitalSignature\nextendedKeyUsage=serverAuth\n")
} >/dev/null 2>&1
chmod 600 ./*.key
check "chain built" "OK" "$("$OPENSSL" verify -CAfile root.pem -untrusted int.pem leaf.pem 2>&1)"

PORT=$(( (RANDOM % 20000) + 30000 ))
"$OPENSSL" s_server -accept "127.0.0.1:$PORT" -cert leaf.pem -key leaf.key -cert_chain int.pem \
  -tls1_3 -groups X25519MLKEM768:X25519 -www -quiet >/dev/null 2>&1 &
SRV=$!
for _ in $(seq 1 50); do kill -0 "$SRV" 2>/dev/null || { echo "FAIL: s_server exited early"; exit 1; }; (exec 3<>"/dev/tcp/127.0.0.1/$PORT") 2>/dev/null && break; sleep 0.1; done
sc() { "$OPENSSL" s_client -connect "127.0.0.1:$PORT" -servername example.com -verify_hostname example.com -CAfile root.pem "$@" </dev/null 2>&1; }
show() { grep -E "Protocol|Negotiated TLS1.3 group|Peer Temp Key|Server Temp Key|Peer signature type|Verify return code" <<<"$1" | sed 's/^ *//' | sort -u; }

echo; echo "=== a. hybrid group X25519MLKEM768 ==="
O=$(sc -tls1_3 -groups X25519MLKEM768); show "$O"
check "a: hybrid negotiated" "Negotiated TLS1.3 group: X25519MLKEM768" "$O"
check "a: TLS 1.3" "TLSv1\.3" "$O"
check "a: chain verified" "Verify return code: 0 \(ok\)" "$O"

echo; echo "=== b. classical only (X25519) ==="
O=$(sc -tls1_3 -groups X25519); show "$O"
check "b: classical X25519" "(Negotiated TLS1.3 group|Peer Temp Key): X25519" "$O"
if grep -q "MLKEM" <<<"$O"; then echo "FAIL: b: no hybrid expected"; FAIL=1; else echo "PASS: b: no hybrid"; PASS=$((PASS+1)); fi

echo; echo "=== c. -showcerts: key and signature of each certificate ==="
O=$(sc -tls1_3 -showcerts)
awk '/-----BEGIN CERTIFICATE-----/{n++; f=sprintf("chain-%d.pem",n); p=1} p{print > f} /-----END CERTIFICATE-----/{p=0; close(f)}' <<<"$O"
cp root.pem chain-root.pem
for f in chain-1.pem chain-2.pem chain-root.pem; do
  [ -f "$f" ] || continue
  T=$("$OPENSSL" x509 -in "$f" -noout -text)
  SUBJ=$("$OPENSSL" x509 -in "$f" -noout -subject | sed 's/^subject=//')
  PK=$(grep -m1 "Public Key Algorithm" <<<"$T" | sed 's/.*: //')
  SZ=$(grep -m1 -E "Public-Key: \(" <<<"$T" | sed 's/.*(\(.*\))/\1/')
  CV=$(grep -m1 -E "ASN1 OID|NIST CURVE" <<<"$T" | sed 's/.*: //')
  SG=$(grep -m1 "Signature Algorithm" <<<"$T" | sed 's/.*: //')
  echo "$f | $SUBJ | key: $PK $SZ $CV | signed with: $SG"
  case "$f" in
    chain-1.pem) check "c: leaf ECDSA P-256" "prime256v1" "$T";;
    chain-2.pem) check "c: intermediate CA ECDSA P-256" "prime256v1" "$T"; check "c: intermediate signed by RSA root" "sha256WithRSAEncryption" "$SG";;
    chain-root.pem) check "c: root RSA 3072" "Public-Key: \(3072 bit\)" "$T";;
  esac
done
check "c: server sent 2 certificates" "^2$" "$(grep -c 'BEGIN CERTIFICATE' <<<"$O")"

echo; echo "=== result: $PASS PASS, FAIL=$FAIL ==="
[ "$FAIL" -eq 0 ] && echo "ALL PASS"
exit "$FAIL"
