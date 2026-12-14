#!/bin/bash
# Lab test: starts the nginx built by build.sh with lab/nginx.conf.example and checks it with
# openssl s_client. Run as root in the same container, without network (loopback only).
# Only reads from the server; one handshake per check. Not meant for servers you do not operate.
set -uo pipefail
OSSL="${OSSL:-/opt/openssl-3.5.10}"
NGX="${NGX:-/opt/nginx-1.30.9}"
export PATH="$OSSL/bin:$PATH"
export LD_LIBRARY_PATH="$OSSL/lib"
FAIL=0
check() { # check "name" "pattern" "text"
  if grep -qE -- "$2" <<<"$3"; then echo "PASS: $1"; else echo "FAIL: $1 (expected /$2/)"; FAIL=1; fi
}
sc() { # s_client wrapper: sc <extra args...>; talks to example.com
  openssl s_client -connect "$HOSTPORT" -servername example.com -CAfile /etc/nginx/tls/root.pem "$@" </dev/null 2>&1
}

echo "=== lab date: $(date -u +%Y-%m-%dT%H:%M:%SZ) ==="
echo "=== versions ==="
openssl version
"$NGX/sbin/nginx" -V 2>&1

ip link set lo up 2>/dev/null || true
touch /etc/hosts
grep -q example.com /etc/hosts || echo "127.0.0.1 example.com" >> /etc/hosts
/lab/gen-certs.sh /etc/nginx/tls >/dev/null 2>&1
mkdir -p /var/log/nginx
cp /lab/nginx.conf.example /etc/nginx/nginx.conf
# Lab only: the sandbox maps just uid 0, so nginx cannot chown its temp dirs to the default worker user.
sed -i '1i user root;' /etc/nginx/nginx.conf

echo "=== nginx -t ==="
T=$("$NGX/sbin/nginx" -t 2>&1); echo "$T"
check "nginx -t" "test is successful" "$T"
"$NGX/sbin/nginx"; sleep 1

HOSTPORT=example.com:443
echo; echo "=== 1. hybrid group requested, TLS 1.3 ==="
O=$(sc -tls1_3 -groups X25519MLKEM768); echo "$O" | grep -E "Protocol|Negotiated TLS1.3 group|Cipher is|Verification|Verify return|Peer signature|Peer Temp Key|Server Temp Key|Signature type" 
check "hybrid negotiated" "Negotiated TLS1.3 group: X25519MLKEM768" "$O"
check "TLS 1.3" "Protocol *: TLSv1.3" "$O"
check "chain verifies (lab root)" "Verify return code: 0 \(ok\)" "$O"

echo; echo "=== 2. classical group only (negative test) ==="
O=$(sc -tls1_3 -groups X25519); echo "$O" | grep -E "Negotiated TLS1.3 group|Temp Key|Verification"
check "fallback to X25519" "Peer Temp Key: X25519, 253 bits" "$O"

echo; echo "=== 3. client default groups (no -groups) ==="
O=$(sc -tls1_3); echo "$O" | grep -E "Negotiated TLS1.3 group"
check "default client offers hybrid" "Negotiated TLS1.3 group: X25519MLKEM768" "$O"

echo; echo "=== 4. TLS 1.2 (no hybrid in TLS 1.2) ==="
O=$(sc -tls1_2); echo "$O" | grep -E "Protocol|Cipher is|Server Temp Key|Negotiated"
check "TLS 1.2 works" "Protocol *: TLSv1.2" "$O"
if grep -q "MLKEM" <<<"$O"; then echo "FAIL: hybrid shown in TLS 1.2"; FAIL=1; else echo "PASS: no hybrid in TLS 1.2"; fi

echo; echo "=== 5. client offers only P-256 ==="
O=$(sc -tls1_3 -groups prime256v1); echo "$O" | grep -E "Negotiated TLS1.3 group|Temp Key|Verification"
check "P-256 accepted" "Peer Temp Key: ECDH, prime256v1" "$O"

echo; echo "=== 6. client offers only a group the server list does not contain (secp384r1) ==="
O=$(sc -tls1_3 -groups secp384r1); echo "$O" | grep -E "Negotiated TLS1.3 group|alert|error|handshake failure|no peer certificate" | head -5
echo "(informational, no PASS/FAIL)"

echo; echo "=== 7. server without ssl_ecdh_curve (port 8443), default client ==="
HOSTPORT=example.com:8443
O=$(sc -tls1_3); echo "$O" | grep -E "Negotiated TLS1.3 group"
echo "(informational: OpenSSL default list)"

HOSTPORT=example.com:443
echo; echo "=== 8. chain check: s_client -showcerts ==="
sc -tls1_3 -showcerts > /tmp/showcerts.txt
grep -E "^ *[0-9] s:|^ *i:|^ *a:|^ *v:|Certificate chain|Verification|Verify return" /tmp/showcerts.txt
N=$(grep -c "BEGIN CERTIFICATE" /tmp/showcerts.txt)
echo "certificates sent by server: $N"
[ "$N" = 2 ] && echo "PASS: server sent leaf + intermediate" || { echo "FAIL: expected 2 certificates"; FAIL=1; }
echo "--- split into files and inspect each ---"
mkdir -p /tmp/chain && cd /tmp/chain && rm -f c*.pem
awk '/BEGIN CERTIFICATE/{n++; on=1} on{print > ("c" n ".pem")} /END CERTIFICATE/{on=0; close("c" n ".pem")}' /tmp/showcerts.txt
for f in c1.pem c2.pem; do
  echo "# $f"
  openssl x509 -in $f -noout -subject -issuer -dates -ext basicConstraints
  openssl x509 -in $f -noout -text | grep -E "Signature Algorithm|Public Key Algorithm" | sort -u
done
echo "--- openssl verify -show_chain ---"
V=$(openssl verify -CAfile /etc/nginx/tls/root.pem -untrusted c2.pem -show_chain -verify_hostname example.com c1.pem 2>&1); echo "$V"
check "openssl verify" "c1.pem: OK" "$V"
echo "--- chain without the intermediate (negative test) ---"
V=$(openssl verify -CAfile /etc/nginx/tls/root.pem c1.pem 2>&1); echo "$V" | head -3
echo "(informational: a server that omits the intermediate fails this way)"

echo; echo "=== 9. curl ==="
curl -V | head -2
CO=$(curl -sv --curves X25519MLKEM768 --cacert /etc/nginx/tls/root.pem https://example.com/ -o /dev/null 2>&1); echo "$CO" | grep -iE "SSL connection|HTTP/2 200|curl: \\("
check "curl hybrid" "X25519MLKEM768" "$CO"

grp() { # print the negotiated group as one line
  local l
  l=$(grep -E "Negotiated TLS1.3 group: |Peer Temp Key: " <<<"$1" | head -1 | sed 's/^ *//')
  echo "${l:-<no group line>}"
}
echo; echo "=== 10. order of groups (P2): which side decides the group in TLS 1.3 ==="
for HP in example.com:443 example.com:9444 example.com:9446 example.com:9445; do
  HOSTPORT=$HP
  case $HP in
    example.com:443)  echo "--- port 443: ssl_ecdh_curve X25519MLKEM768:X25519:prime256v1 (default ssl_prefer_server_ciphers = off)";;
    example.com:9444) echo "--- port 9444: ssl_ecdh_curve prime256v1:X25519:X25519MLKEM768 (default ssl_prefer_server_ciphers = off)";;
    example.com:9446) echo "--- port 9446: ssl_ecdh_curve X25519MLKEM768:X25519:prime256v1, ssl_prefer_server_ciphers on";;
    example.com:9445) echo "--- port 9445: ssl_ecdh_curve prime256v1:X25519:X25519MLKEM768, ssl_prefer_server_ciphers on";;
  esac
  for G in "X25519MLKEM768:X25519:prime256v1" "prime256v1:X25519:X25519MLKEM768" "X25519:X25519MLKEM768" "X25519MLKEM768:X25519" "prime256v1:X25519" "X25519:prime256v1"; do
    O=$(sc -tls1_3 -groups "$G")
    echo "client -groups $G  ->  $(grp "$O")"
  done
done
echo "(informational: records the negotiated group for each combination)"

echo; echo "=== 11. rollback (P1): server with ssl_ecdh_curve X25519:prime256v1 (port 9443) ==="
HOSTPORT=example.com:9443
O=$(sc -tls1_3 -groups X25519MLKEM768:X25519); echo "$O" | grep -E "Negotiated TLS1.3 group|Temp Key|Verify return" | head -3
check "rollback: hybrid-capable client gets X25519" "Peer Temp Key: X25519, 253 bits" "$O"
if grep -q "MLKEM" <<<"$O"; then echo "FAIL: hybrid still negotiated after rollback"; FAIL=1; else echo "PASS: no hybrid after rollback"; fi
O=$(sc -tls1_3); echo "$O" | grep -E "Negotiated TLS1.3 group|Temp Key" | head -2
check "rollback: default client gets X25519" "Peer Temp Key: X25519, 253 bits" "$O"

echo; echo "=== 12. server without ssl_ecdh_curve (port 8443), hybrid-capable client ==="
HOSTPORT=example.com:8443
O=$(sc -tls1_3 -groups X25519MLKEM768:X25519); echo "$O" | grep -E "Negotiated TLS1.3 group|Temp Key" | head -2
check "removing the directive keeps the hybrid (OpenSSL default list)" "Negotiated TLS1.3 group: X25519MLKEM768" "$O"

echo; echo "=== 13. private key permissions (lab) ==="
ls -l /etc/nginx/tls/privkey.pem | awk '{print $1, $3, $4, $NF}'

"$NGX/sbin/nginx" -s stop
echo; echo "=== result: $([ $FAIL = 0 ] && echo ALL PASS || echo FAILURES) ==="
exit $FAIL
