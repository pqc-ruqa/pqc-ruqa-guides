#!/bin/bash
# End-to-end lab test for HAProxy + OpenSSL 3.5.10 with X25519MLKEM768.
# Runs without root privileges on 127.0.0.1 ephemeral ports using a temporary directory.
# License: MIT (see LICENSE-CODE in repository root).
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
HAPROXY="${HAPROXY:-$(command -v haproxy || echo /usr/sbin/haproxy)}"
OPENSSL="${OPENSSL:-$(command -v openssl)}"
CURL="${CURL:-$(command -v curl)}"

if [ ! -x "$HAPROXY" ]; then
  echo "FAIL: haproxy binary not found at $HAPROXY" >&2
  exit 1
fi

TMPDIR="$(mktemp -d)"
HAP_PID=""
HAP_NOCURVES_PID=""
cleanup() {
  for p in "$HAP_PID" "$HAP_NOCURVES_PID"; do
    if [ -n "$p" ] && kill -0 "$p" 2>/dev/null; then
      kill "$p" 2>/dev/null || true
      wait "$p" 2>/dev/null || true
    fi
  done
  rm -rf "$TMPDIR"
}
trap cleanup EXIT

FAIL=0
PASS_COUNT=0
check() {
  local label="$1" pattern="$2" text="$3"
  if grep -Fq -- "$pattern" <<<"$text"; then
    echo "PASS: $label"
    PASS_COUNT=$((PASS_COUNT + 1))
  else
    echo "FAIL: $label (expected: $pattern)"
    FAIL=1
  fi
}

check_absent() {
  local label="$1" pattern="$2" text="$3"
  if grep -Fq -- "$pattern" <<<"$text"; then
    echo "FAIL: $label (unexpected: $pattern)"
    FAIL=1
  else
    echo "PASS: $label"
    PASS_COUNT=$((PASS_COUNT + 1))
  fi
}

echo "=== 0. versions ==="
"$HAPROXY" -vv 2>&1 | grep -E "^(HAProxy version|Status:|Built with OpenSSL|Running on OpenSSL)"
"$OPENSSL" version
"$CURL" --version | head -n 1

echo
echo "=== 1. throw-away lab certificates (ECDSA P-256) ==="
bash "$SCRIPT_DIR/gen-certs.sh" "$TMPDIR/certs" >/dev/null 2>&1
"$OPENSSL" verify -CAfile "$TMPDIR/certs/root.pem" -untrusted "$TMPDIR/certs/inter.pem" -show_chain "$TMPDIR/certs/server.pem"
PERMS="$(stat -c '%a' "$TMPDIR/certs/example.com.pem")"
echo "example.com.pem mode: $PERMS"
check "PEM bundle mode is 600" "600" "$PERMS"

PORT_MAIN=18443
PORT_INCOMPLETE=18444
PORT_NOCURVES=18445

write_main_cfg() {
  local curves_line="$1"
  cat > "$TMPDIR/haproxy-main.cfg" <<EOF
global
    master-worker
    ssl-default-bind-options ssl-min-ver TLSv1.2 no-tls-tickets
    $curves_line
    ssl-default-bind-ciphersuites TLS_AES_256_GCM_SHA384:TLS_CHACHA20_POLY1305_SHA256:TLS_AES_128_GCM_SHA256
    ssl-default-bind-ciphers ECDHE-ECDSA-AES256-GCM-SHA384:ECDHE-RSA-AES256-GCM-SHA384:ECDHE-ECDSA-CHACHA20-POLY1305:ECDHE-RSA-CHACHA20-POLY1305:ECDHE-ECDSA-AES128-GCM-SHA256:ECDHE-RSA-AES128-GCM-SHA256

defaults
    mode http
    timeout connect 5s
    timeout client 10s
    timeout server 10s

frontend https_main
    bind 127.0.0.1:$PORT_MAIN ssl crt $TMPDIR/certs/example.com.pem alpn h2,http/1.1
    http-request return status 200 content-type text/plain lf-string "ok\n"

frontend https_incomplete
    bind 127.0.0.1:$PORT_INCOMPLETE ssl crt $TMPDIR/certs/incomplete.pem alpn h2,http/1.1
    http-request return status 200 content-type text/plain lf-string "ok\n"
EOF
}

cat > "$TMPDIR/haproxy-nocurves.cfg" <<EOF
global
    ssl-default-bind-options ssl-min-ver TLSv1.2 no-tls-tickets

defaults
    mode http
    timeout connect 5s
    timeout client 10s
    timeout server 10s

frontend https_nocurves
    bind 127.0.0.1:$PORT_NOCURVES ssl crt $TMPDIR/certs/example.com.pem alpn h2,http/1.1
    http-request return status 200 content-type text/plain lf-string "ok\n"
EOF

echo
echo "=== 2. config validation (haproxy -c -V) ==="
write_main_cfg "ssl-default-bind-curves X25519MLKEM768:X25519:prime256v1"
CFG_OUT="$("$HAPROXY" -c -V -f "$TMPDIR/haproxy-main.cfg" 2>&1)"
echo "$CFG_OUT"
check "haproxy -c -V accepts X25519MLKEM768 config" "Configuration file is valid" "$CFG_OUT"

"$HAPROXY" -f "$TMPDIR/haproxy-main.cfg" -W -db >/dev/null 2>&1 &
HAP_PID=$!
"$HAPROXY" -f "$TMPDIR/haproxy-nocurves.cfg" -db >/dev/null 2>&1 &
HAP_NOCURVES_PID=$!

# Wait until main port listens
for _ in $(seq 1 30); do
  if "$OPENSSL" s_client -connect "127.0.0.1:$PORT_MAIN" -servername example.com -tls1_3 </dev/null >/dev/null 2>&1; then
    break
  fi
  sleep 0.1
done

sc_http() {
  local port="$1"; shift
  printf 'GET / HTTP/1.1\r\nHost: example.com\r\nConnection: close\r\n\r\n' | \
    "$OPENSSL" s_client -ign_eof -connect "127.0.0.1:$port" -servername example.com -CAfile "$TMPDIR/certs/root.pem" "$@" 2>&1 || true
}

sc_summary() {
  grep -E "^(Protocol:|New, TLS|Negotiated TLS1.3 group:|Peer Temp Key:|Peer signature type:|Verify return code:|HTTP/1.1 )" <<<"$1" || true
}

echo
echo "=== 3. TLS 1.3 hybrid client (-groups X25519MLKEM768) ==="
O="$(sc_http "$PORT_MAIN" -tls1_3 -groups X25519MLKEM768)"
sc_summary "$O"
check "hybrid group negotiated" "Negotiated TLS1.3 group: X25519MLKEM768" "$O"
check "TLS 1.3 protocol" "Protocol: TLSv1.3" "$O"
check "classical ECDSA P-256 server signature" "Peer signature type: ecdsa_secp256r1_sha256" "$O"
check "certificate chain verified" "Verify return code: 0 (ok)" "$O"
check "HTTP 200 over hybrid TLS 1.3" "HTTP/1.1 200 OK" "$O"

echo
echo "=== 4. TLS 1.3 default OpenSSL 3.5.10 client (no -groups) ==="
O="$(sc_http "$PORT_MAIN" -tls1_3)"
sc_summary "$O"
check "default client negotiates X25519MLKEM768" "Negotiated TLS1.3 group: X25519MLKEM768" "$O"

echo
echo "=== 5. classical fallback client (-groups X25519) ==="
O="$(sc_http "$PORT_MAIN" -tls1_3 -groups X25519)"
sc_summary "$O"
check "fallback to X25519" "Peer Temp Key: X25519, 253 bits" "$O"
check_absent "no MLKEM on X25519 fallback" "MLKEM" "$O"
check "HTTP 200 on X25519 fallback" "HTTP/1.1 200 OK" "$O"

echo
echo "=== 6. classical fallback client (-groups prime256v1) ==="
O="$(sc_http "$PORT_MAIN" -tls1_3 -groups prime256v1)"
sc_summary "$O"
check "fallback to prime256v1" "Peer Temp Key: ECDH, prime256v1, 256 bits" "$O"
check_absent "no MLKEM on prime256v1 fallback" "MLKEM" "$O"
check "HTTP 200 on prime256v1 fallback" "HTTP/1.1 200 OK" "$O"

echo
echo "=== 7. TLS 1.2 client (no hybrid group) ==="
O="$(sc_http "$PORT_MAIN" -tls1_2)"
sc_summary "$O"
check "TLS 1.2 connects" "Protocol: TLSv1.2" "$O"
check_absent "TLS 1.2 has no MLKEM" "MLKEM" "$O"

echo
echo "=== 8. negative test: TLS 1.1 rejected by server (ssl-min-ver TLSv1.2) ==="
O="$(sc_http "$PORT_MAIN" -tls1_1 -cipher 'DEFAULT:@SECLEVEL=0')"
grep -E "alert|protocol version|Cipher is" <<<"$O" | head -n 3 || true
check "server rejects TLS 1.1 with alert" "alert protocol version" "$O"
check_absent "TLS 1.1 does not return HTTP 200" "HTTP/1.1 200 OK" "$O"

echo
echo "=== 9. negative test: unsupported group secp384r1 rejected ==="
O="$(sc_http "$PORT_MAIN" -tls1_3 -groups secp384r1)"
grep -E "alert|handshake failure|Cipher is" <<<"$O" | head -n 3 || true
check "server rejects secp384r1 with handshake failure" "alert handshake failure" "$O"
check_absent "secp384r1 does not return HTTP 200" "HTTP/1.1 200 OK" "$O"

echo
echo "=== 10. negative test: incomplete PEM bundle (missing intermediate CA) ==="
O="$(sc_http "$PORT_INCOMPLETE" -tls1_3 -groups X25519MLKEM768)"
grep -E "verify error|Verify return code" <<<"$O" | head -n 3 || true
check "missing intermediate causes verify error 20" "verify error:num=20:unable to get local issuer certificate" "$O"

echo
echo "=== 11. curl 8.14.1 client (--http2 --curves X25519MLKEM768) ==="
O="$("$CURL" -sS -v --http2 --curves X25519MLKEM768 --cacert "$TMPDIR/certs/root.pem" \
  --resolve "example.com:$PORT_MAIN:127.0.0.1" "https://example.com:$PORT_MAIN/" 2>&1 || true)"
grep -E "SSL connection using|HTTP/2 200|^ok$" <<<"$O" || true
check "curl negotiates X25519MLKEM768" "X25519MLKEM768" "$O"
check "curl gets HTTP/2 200" "HTTP/2 200" "$O"

echo
echo "=== 12. server without ssl-default-bind-curves (OpenSSL 3.5 default list) ==="
O="$(sc_http "$PORT_NOCURVES" -tls1_3 -groups X25519MLKEM768:X25519)"
sc_summary "$O"
check "omitting curves keeps X25519MLKEM768 via OpenSSL 3.5 default" "Negotiated TLS1.3 group: X25519MLKEM768" "$O"

echo
echo "=== 13. live reload rollback (ssl-default-bind-curves X25519:prime256v1 + SIGUSR2) ==="
write_main_cfg "ssl-default-bind-curves X25519:prime256v1"
CFG_RB="$("$HAPROXY" -c -V -f "$TMPDIR/haproxy-main.cfg" 2>&1)"
echo "$CFG_RB"
check "haproxy -c -V accepts rollback config" "Configuration file is valid" "$CFG_RB"
kill -USR2 "$HAP_PID"
sleep 0.5
O="$(sc_http "$PORT_MAIN" -tls1_3 -groups X25519MLKEM768:X25519)"
sc_summary "$O"
check "after live reload rollback, hybrid client gets X25519" "Peer Temp Key: X25519, 253 bits" "$O"
check_absent "after live reload rollback, no MLKEM negotiated" "MLKEM" "$O"
O="$(sc_http "$PORT_MAIN" -tls1_3)"
sc_summary "$O"
check "after live reload rollback, default client gets X25519" "Peer Temp Key: X25519, 253 bits" "$O"

echo
echo "=== result: $PASS_COUNT PASS, $([ "$FAIL" -eq 0 ] && echo "0 FAIL — ALL PASS" || echo "FAILURES") ==="
exit "$FAIL"
