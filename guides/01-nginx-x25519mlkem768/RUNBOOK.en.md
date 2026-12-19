# Runbook 1: nginx with the hybrid group X25519MLKEM768

> Language: **EN** · Česky: [RUNBOOK.md](RUNBOOK.md)
>
> Step-by-step operational procedure. The technical specification, full context and legal notice are in [README.en.md](README.en.md); this runbook does not repeat them and the same notice applies to it. Verified versions and date: OpenSSL 3.5.10, nginx 1.30.9, Debian 13 (x86_64), last verified 14 December 2026 – see [VERIFIED.md](VERIFIED.md) and [lab/](lab/).
> License: texts [CC BY 4.0](../../LICENSE), commands and configuration examples [MIT](../../LICENSE-CODE).

## 1. Pre-checks

```bash
/opt/nginx-1.30.9/sbin/nginx -V 2>&1 | head -4
```

Expected (lab): `nginx version: nginx/1.30.9` and `built with OpenSSL 3.5.10 1 Dec 2026`. If nginx is not built yet, follow [README.en.md](README.en.md), section 1, or the script [lab/build.sh](lab/build.sh). The client used for checks needs OpenSSL ≥ 3.5 (`openssl version`).

## 2. Backup

Back up the existing configuration before the change (the `--conf-path` from [README.en.md](README.en.md), section 1):

```bash
cp -a /etc/nginx/nginx.conf /etc/nginx/nginx.conf.bak-YYYYMMDD
```

The backup command was not part of the lab run (NOT VERIFIED). Keep the old nginx in place in its own prefix for a possible rollback.

## 3. Apply

1. In the `server` block set (full file: [lab/nginx.conf.example](lab/nginx.conf.example); the server blocks on ports 8443 and 9443–9446 and the line `user root;` are lab-only):
   ```nginx
   ssl_protocols TLSv1.2 TLSv1.3;
   ssl_ecdh_curve X25519MLKEM768:X25519:prime256v1;
   ```
2. Test the configuration and reload:
   ```bash
   /opt/nginx-1.30.9/sbin/nginx -t
   /opt/nginx-1.30.9/sbin/nginx -s reload
   ```
   A live reload was not tested in the lab (NOT VERIFIED).

## 4. Verify (expected output)

```bash
openssl s_client -connect example.com:443 -servername example.com -tls1_3 -groups X25519MLKEM768 </dev/null
```

Expected (lab): `Negotiated TLS1.3 group: X25519MLKEM768`, `Protocol: TLSv1.3`, `Peer signature type: ecdsa_secp256r1_sha256`.

```bash
openssl s_client -connect example.com:443 -servername example.com -tls1_3 -groups X25519 </dev/null
```

Expected (lab): `Peer Temp Key: X25519, 253 bits` – a client without the hybrid still connects.

```bash
openssl s_client -connect example.com:443 -servername example.com -tls1_3 -showcerts </dev/null > showcerts.txt
```

Expected: `Verify return code: 0 (ok)` and a complete chain (see [README.en.md](README.en.md), section 4). Full lab run: [lab/test.sh](lab/test.sh), output [lab/logs/](lab/logs/).

## 5. Rollback

1. Restore the backup: `cp -a /etc/nginx/nginx.conf.bak-YYYYMMDD /etc/nginx/nginx.conf` (NOT VERIFIED), or set classical groups only `ssl_ecdh_curve X25519:prime256v1;` – do not remove the `ssl_ecdh_curve` line (without it the OpenSSL 3.5 default list applies, which includes the hybrid).
2. `/opt/nginx-1.30.9/sbin/nginx -t` and `/opt/nginx-1.30.9/sbin/nginx -s reload` (reload NOT VERIFIED).
3. Check the rollback:
   ```bash
   openssl s_client -connect example.com:443 -servername example.com -tls1_3 -groups X25519MLKEM768:X25519 </dev/null
   ```
   Expected (lab, test 11): `Peer Temp Key: X25519, 253 bits`.
4. If problems persist, start the original nginx from its prefix.

## 6. Change log template

| Date | Host | Version | Verification result | Performed by |
|---|---|---|---|---|
| YYYY-MM-DD HH:MM | `example.com` | OpenSSL 3.5.10, nginx 1.30.9 | … | … |
