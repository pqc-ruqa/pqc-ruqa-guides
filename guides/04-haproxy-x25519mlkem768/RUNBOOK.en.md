# Runbook 4: HAProxy with the hybrid group X25519MLKEM768

> Language: **EN** · Česky: [RUNBOOK.md](RUNBOOK.md)
>
> Step-by-step operational procedure. The technical specification, full context and legal notice are in [README.en.md](README.en.md); this runbook does not repeat them and the same notice applies to it. Verified versions and date: OpenSSL 3.5.10, HAProxy 3.0.11-1+deb13u5, Debian 13 (x86_64), last verified 22 December 2026 – see [VERIFIED.md](VERIFIED.md) and [lab/](lab/). Run commands only against servers you operate or have permission to test.
> License: texts [CC BY 4.0](../../LICENSE), commands and configuration examples [MIT](../../LICENSE-CODE).

## 1. Pre-checks

```bash
/usr/sbin/haproxy -vv | grep -E '^(HAProxy version|Running on OpenSSL)'
openssl version
```

Expected (lab): `HAProxy version 3.0.11-1+deb13u5` and `Running on OpenSSL version : OpenSSL 3.5.10 1 Dec 2026`. If HAProxy is not installed yet, follow [README.en.md](README.en.md), section 1. The client used for checks needs OpenSSL ≥ 3.5.

## 2. Backup

Back up the existing configuration before the change (the backup command was not part of the lab run – NOT VERIFIED):

```bash
sudo cp -a /etc/haproxy/haproxy.cfg /etc/haproxy/haproxy.cfg.bak-YYYYMMDD
```

## 3. Apply

1. Verify the PEM bundle for `crt` (server certificate + intermediate CA + private key, mode `0600`; see [README.en.md](README.en.md), section 2).
2. In the `global` section of `/etc/haproxy/haproxy.cfg`, set (full example: [lab/haproxy.cfg.example](lab/haproxy.cfg.example)):
   ```haproxy
   ssl-default-bind-curves X25519MLKEM768:X25519:prime256v1
   ssl-default-bind-options ssl-min-ver TLSv1.2 no-tls-tickets
   ```
3. Validate the syntax and reload:
   ```bash
   /usr/sbin/haproxy -c -V -f /etc/haproxy/haproxy.cfg
   sudo systemctl reload haproxy
   ```
   Expected from `haproxy -c -V`: `Configuration file is valid`. Note: `systemctl reload haproxy` was not tested in the lab (NOT VERIFIED); a live reload was tested in the lab using `master-worker` + `SIGUSR2`.

## 4. Verify (expected output)

```bash
openssl s_client -connect example.com:443 -servername example.com -tls1_3 -groups X25519MLKEM768 </dev/null
```

Expected (lab): `Negotiated TLS1.3 group: X25519MLKEM768`, `Protocol: TLSv1.3`, `Peer signature type: ecdsa_secp256r1_sha256`, `Verify return code: 0 (ok)`.

```bash
openssl s_client -connect example.com:443 -servername example.com -tls1_3 -groups X25519 </dev/null
```

Expected (lab): `Peer Temp Key: X25519, 253 bits` – a client without the hybrid still connects.

Full unprivileged lab run: `bash lab/test.sh` ([lab/test.sh](lab/test.sh)), output in [lab/logs/](lab/logs/).

## 5. Rollback

1. Restore the backup `sudo cp -a /etc/haproxy/haproxy.cfg.bak-YYYYMMDD /etc/haproxy/haproxy.cfg` (NOT VERIFIED), or explicitly set classical groups only in `global`:
   ```haproxy
   ssl-default-bind-curves X25519:prime256v1
   ```
   **Do not remove the `ssl-default-bind-curves` line:** without it, the OpenSSL 3.5 default list applies, which includes the hybrid (lab, test 12).
2. Validate the configuration and reload:
   ```bash
   /usr/sbin/haproxy -c -V -f /etc/haproxy/haproxy.cfg
   sudo systemctl reload haproxy
   ```
   (`systemctl reload haproxy` NOT VERIFIED; a live reload was tested in the lab via `SIGUSR2`, test 13.)
3. Check the rollback:
   ```bash
   openssl s_client -connect example.com:443 -servername example.com -tls1_3 -groups X25519MLKEM768:X25519 </dev/null
   ```
   Expected (lab, test 13): `Peer Temp Key: X25519, 253 bits`, no `MLKEM`.

## 6. Change log template

| Date | Host | Version | Verification result | Performed by |
|---|---|---|---|---|
| YYYY-MM-DD HH:MM | `example.com` | OpenSSL 3.5.10, HAProxy 3.0.11-1+deb13u5 | … | … |
