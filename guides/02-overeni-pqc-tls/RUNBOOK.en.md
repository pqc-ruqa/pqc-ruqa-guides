# Runbook 2: checking the hybrid key exchange X25519MLKEM768 and the certificate chain

> Language: **EN** · Česky: [RUNBOOK.md](RUNBOOK.md)
>
> Step-by-step operational procedure. The technical specification, full context and legal notice are in [README.en.md](README.en.md); this runbook does not repeat them and the same notice applies to it. Verified versions and date: OpenSSL 3.5.10, Debian 13 (x86_64), last verified 19 December 2026 – see [VERIFIED.md](VERIFIED.md) and [lab/](lab/). Run the commands only against servers you operate yourself or have permission to test.
> License: texts [CC BY 4.0](../../LICENSE), commands and configuration examples [MIT](../../LICENSE-CODE).

## 1. Pre-checks

```bash
openssl version
```

Expected: OpenSSL ≥ 3.5 (lab: `OpenSSL 3.5.10 1 Dec 2026 (Library: OpenSSL 3.5.10 1 Dec 2026)`). The target server is shown as `example.com` (IPv4 `192.0.2.10`, IPv6 `2001:db8::10`).

## 2. Backup

Not needed: the procedure is a read-only check from the client and does not change the server configuration.

## 3. Execute

Lab test (local only, `127.0.0.1`, no external network):

```bash
bash lab/test.sh            # or OPENSSL=/opt/openssl-3.5.10/bin/openssl bash lab/test.sh
```

Check your own server:

```bash
openssl s_client -connect example.com:443 -servername example.com -verify_hostname example.com \
  -tls1_3 -groups X25519MLKEM768 </dev/null 2>&1 \
  | grep -E "Protocol|Negotiated TLS1.3 group|Peer Temp Key|Server Temp Key|Peer signature type|Verify return code"

openssl s_client -connect example.com:443 -servername example.com \
  -tls1_3 -groups X25519 </dev/null 2>&1 | grep -E "Negotiated TLS1.3 group|Peer Temp Key"
```

Certificate chain: commands from [README.en.md](README.en.md), section 3 (`-showcerts`, `openssl x509`, `openssl verify`).

## 4. Verify (expected output)

- [lab/test.sh](lab/test.sh): lab 12 PASS, 0 FAIL, exit code 0 ([VERIFIED.md](VERIFIED.md)).
- Hybrid: `Negotiated TLS1.3 group: X25519MLKEM768`, `Protocol: TLSv1.3`, `Verify return code: 0 (ok)`.
- Classical group: `X25519` and no `MLKEM`.
- Chain: `openssl verify -show_chain -CAfile root.pem -untrusted cert-2.pem cert-1.pem` ends with `OK`.

## 5. Rollback

N/A – the procedure is a read-only check only and changes nothing on the server.

## 6. Change log template

| Date | Host | Version | Verification result | Performed by |
|---|---|---|---|---|
| YYYY-MM-DD HH:MM | `example.com` | OpenSSL 3.5.10 (client) | … | … |
