#!/bin/bash
# Lab test for guide 3: local only (127.0.0.1, ephemeral port), no root, no change to /etc/ssh.
# Starts an unprivileged sshd with a throw-away ed25519 host key and checks negotiated KEX with ssh -vv.
set -euo pipefail
SSH="${SSH:-ssh}"
SSHD="${SSHD:-$(command -v sshd || echo /usr/sbin/sshd)}"
LIBEXEC="${LIBEXEC:-$(dirname "$(dirname "$SSHD")")/lib/openssh}"
PASS=0; FAIL=0
check() { if grep -qE -- "$2" <<<"$3"; then echo "PASS: $1"; PASS=$((PASS+1)); else echo "FAIL: $1 (expected /$2/)"; FAIL=$((FAIL+1)); fi; }
W=$(mktemp -d); SRV=""
stop_srv() {
  if [ -n "$SRV" ] && kill -0 "$SRV" 2>/dev/null; then kill "$SRV" 2>/dev/null || true; wait "$SRV" 2>/dev/null || true; fi
  SRV=""
}
cleanup() { stop_srv; rm -rf "$W"; }
trap cleanup EXIT

echo "=== versions ==="
V=$("$SSH" -V 2>&1); echo "client: $V"
SV=$("$SSHD" -V 2>&1 || true); echo "server: $SV"
check "OpenSSH >= 9.9 (client)" "OpenSSH_(9\.9|[1-9][0-9]\.)" "$V"
KEX=$("$SSH" -Q kex)
check "client offers mlkem768x25519-sha256" "^mlkem768x25519-sha256$" "$KEX"
check "client offers sntrup761x25519-sha512" "^sntrup761x25519-sha512(@openssh.com)?$" "$KEX"

ssh-keygen -q -t ed25519 -N "" -f "$W/host_ed25519" -C lab-host
ssh-keygen -q -t ed25519 -N "" -f "$W/user_ed25519" -C lab-user
cp "$W/user_ed25519.pub" "$W/authorized_keys"
PORT=$(( 30000 + RANDOM % 20000 ))

write_cfg() { # $1 = KexAlgorithms
  cat > "$W/sshd_config" <<EOF
Port $PORT
ListenAddress 127.0.0.1
HostKey $W/host_ed25519
PidFile $W/sshd.pid
AuthorizedKeysFile $W/authorized_keys
PasswordAuthentication no
KbdInteractiveAuthentication no
PubkeyAuthentication yes
StrictModes no
UsePAM no
KexAlgorithms $1
EOF
  if [ -x "$LIBEXEC/sshd-session" ]; then
    printf 'SshdSessionPath %s\nSshdAuthPath %s\n' "$LIBEXEC/sshd-session" "$LIBEXEC/sshd-auth" >> "$W/sshd_config"
  fi
}
start_srv() {
  "$SSHD" -t -f "$W/sshd_config"
  "$SSHD" -D -e -f "$W/sshd_config" 2>"$W/sshd.log" & SRV=$!
  for _ in $(seq 1 50); do
    if (exec 3<>"/dev/tcp/127.0.0.1/$PORT") 2>/dev/null; then return 0; fi
    kill -0 "$SRV" 2>/dev/null || break; sleep 0.1
  done
  echo "sshd did not start:"; head -n 20 "$W/sshd.log"; exit 1
}
client() { # $1 = client KexAlgorithms
  "$SSH" -vv -p "$PORT" -i "$W/user_ed25519" -o IdentitiesOnly=yes -o BatchMode=yes \
    -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=5 \
    -o KexAlgorithms="$1" 127.0.0.1 'echo LAB_OK' 2>&1 || true
}

echo "=== 1. server PQC-only (mlkem768x25519-sha256) ==="
write_cfg "mlkem768x25519-sha256"
T=$("$SSHD" -T -f "$W/sshd_config" | grep -m1 '^kexalgorithms ' || true); echo "$T"
check "sshd -T shows mlkem only" "^kexalgorithms mlkem768x25519-sha256$" "$T"
start_srv
echo "sshd started (pid alive: $(kill -0 "$SRV" && echo yes))"
O=$(client "mlkem768x25519-sha256"); echo "$O" | grep -m5 'kex: algorithm:' || true
check "client mlkem -> negotiated mlkem768x25519-sha256" "kex: algorithm: mlkem768x25519-sha256" "$O"
check "session command ran" "^LAB_OK" "$O"
O=$(client "curve25519-sha256"); echo "$O" | grep -m1 -E 'no matching key exchange|kex: algorithm:' || true
check "classical-only client rejected" "no matching key exchange method found" "$O"
stop_srv

echo "=== 2. server hybrid + classical fallback ==="
write_cfg "mlkem768x25519-sha256,sntrup761x25519-sha512,sntrup761x25519-sha512@openssh.com,curve25519-sha256"
T=$("$SSHD" -T -f "$W/sshd_config" | grep -m1 '^kexalgorithms ' || true); echo "$T"
check "sshd -T shows mlkem first" "^kexalgorithms mlkem768x25519-sha256," "$T"
start_srv
O=$(client "mlkem768x25519-sha256,curve25519-sha256"); echo "$O" | grep -m5 'kex: algorithm:' || true
check "default-like client -> mlkem768x25519-sha256" "kex: algorithm: mlkem768x25519-sha256" "$O"
O=$(client "sntrup761x25519-sha512"); echo "$O" | grep -m5 'kex: algorithm:' || true
check "9.0-9.8-style client -> sntrup761x25519-sha512" "kex: algorithm: sntrup761x25519-sha512" "$O"
O=$(client "curve25519-sha256"); echo "$O" | grep -m5 'kex: algorithm:' || true
check "classical client -> curve25519-sha256 (NOT PQC)" "kex: algorithm: curve25519-sha256" "$O"
if grep -qE -m1 'kex: algorithm: (mlkem|sntrup)' <<<"$O"; then echo "FAIL: classical run misreported as PQC"; FAIL=$((FAIL+1)); else echo "PASS: classical run not classified as PQC"; PASS=$((PASS+1)); fi
stop_srv

echo "=== summary: $PASS PASS, $FAIL FAIL ==="
[ "$FAIL" -eq 0 ] && echo "ALL PASS"
exit "$FAIL"
