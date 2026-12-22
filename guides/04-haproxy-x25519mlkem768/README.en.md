# Guide 4: HAProxy with the hybrid group X25519MLKEM768

> **Last verified: 22 December 2026** · OpenSSL **3.5.10** · HAProxy **3.0.11** (`3.0.11-1+deb13u5`, LTS 3.0 branch) · Debian 13 (trixie, 13.8), x86_64 · details: [VERIFIED.md](VERIFIED.md)
> Česká verze: [README.md](README.md)
> Operational runbook: [RUNBOOK.en.md](RUNBOOK.en.md)
>
> **Notice.** This guide is an orientational technical description of a procedure we tried in a lab on 22 December 2026 with OpenSSL 3.5.10, HAProxy 3.0.11-1+deb13u5 and Debian 13 (x86_64). It is not an audit or professional advice. Texts, scripts and examples are provided without warranty of any kind and you use them at your own risk. Try them in a test environment first and back up your current configuration. Other versions or systems may behave differently. This does not limit any liability that cannot be excluded by law.

## What this guide covers and what it does not

**Covers:** configuring HAProxy as a TLS 1.3 reverse proxy to offer the hybrid key-exchange group **X25519MLKEM768** (X25519 + ML-KEM-768, RFC 10024, Proposed Standard, August 2026) while keeping classical fallback groups (`X25519`, `prime256v1`), and checking the result with `openssl s_client` and `curl`, including certificate chain verification and rollback.

**Does not cover – important limits:**

- The hybrid group protects **the key exchange only**. **The server certificate and its signature stay classical** (ECDSA P-256 in the lab). Authentication of the server is therefore not post-quantum.
- TLS 1.2 does not get the hybrid group. Only TLS 1.3 does.
- The hybrid group is used only if the client supports it too. Otherwise a classical group (`X25519`, `prime256v1`) is negotiated.
- This guide covers inbound TLS termination (`bind`, i.e. `ssl-default-bind-curves`). Outbound TLS to backend servers (`ssl-default-server-curves`) and QUIC/HTTP/3 are not covered (NOT VERIFIED).
- This guide is orientational and is not an audit or a guarantee. You use it at your own risk; try it outside production before deploying to production (see the notice above). Other systems or versions may behave differently.

## Requirements

- **OpenSSL ≥ 3.5.** ML-KEM is built in; no extra provider is needed. Only `OpenSSL 3.5.10` (`libssl3t64 3.5.10-1~deb13u1`) was tested in the lab.
- **HAProxy must run against OpenSSL ≥ 3.5.** On Debian 13 (trixie), the distribution package `haproxy` (`3.0.11-1+deb13u5`, LTS 3.0 branch) already meets this — building from source is not required on Debian 13. Check `haproxy -vv`: the `Running on OpenSSL version` line must show version 3.5 or higher.
- The client used for checks needs OpenSSL ≥ 3.5 (`openssl version`) or `curl` linked against OpenSSL ≥ 3.5 (`curl 8.14.1` in the lab).
- Before deploying, check whether newer updates for `haproxy` and `openssl` are available in your distribution repository.

## 1. Installation and version check (Debian 13)

On Debian 13 (trixie), install the distribution package:

```bash
sudo apt-get update
sudo apt-get install -y haproxy
```

Verify the HAProxy and OpenSSL versions:

```bash
/usr/sbin/haproxy -vv | grep -E '^(HAProxy version|Status:|Built with OpenSSL|Running on OpenSSL)'
openssl version
```

Lab output:

```text
HAProxy version 3.0.11-1+deb13u5 2026/11/18 - https://haproxy.org/
Status: long-term supported branch - will stop receiving fixes around Q2 2029.
Built with OpenSSL version : OpenSSL 3.5.7 9 Jun 2026
Running on OpenSSL version : OpenSSL 3.5.10 1 Dec 2026
OpenSSL 3.5.10 1 Dec 2026 (Library: OpenSSL 3.5.10 1 Dec 2026)
```

Note: on Debian 13 the `haproxy` binary may reside in `/usr/sbin/haproxy`, which is not always in a non-root user's `PATH`.

## 2. Preparing the PEM bundle for HAProxy

HAProxy expects a single PEM file in the `crt` parameter containing, in this order:
1. the server certificate (leaf),
2. the intermediate CA certificate(s) (without the root CA),
3. the server private key.

```bash
umask 077
cat server.pem inter.pem privkey.pem > /etc/haproxy/certs/example.com.pem
chmod 600 /etc/haproxy/certs/example.com.pem
```

If the intermediate certificate is missing from the PEM file, clients cannot verify the chain (lab test 10: `verify error:num=20:unable to get local issuer certificate`).

## 3. HAProxy configuration

The full example configuration using reserved addresses (RFC 5737 / RFC 3849) is in [lab/haproxy.cfg.example](lab/haproxy.cfg.example). Key directives in `global` and `frontend`:

```haproxy
global
    ssl-default-bind-curves X25519MLKEM768:X25519:prime256v1
    ssl-default-bind-options ssl-min-ver TLSv1.2 no-tls-tickets
    ssl-default-bind-ciphersuites TLS_AES_256_GCM_SHA384:TLS_CHACHA20_POLY1305_SHA256:TLS_AES_128_GCM_SHA256
    ssl-default-bind-ciphers ECDHE-ECDSA-AES256-GCM-SHA384:ECDHE-RSA-AES256-GCM-SHA384:ECDHE-ECDSA-CHACHA20-POLY1305:ECDHE-RSA-CHACHA20-POLY1305:ECDHE-ECDSA-AES128-GCM-SHA256:ECDHE-RSA-AES128-GCM-SHA256

frontend https_in
    bind 192.0.2.10:443 ssl crt /etc/haproxy/certs/example.com.pem alpn h2,http/1.1
    bind [2001:db8::10]:443 ssl crt /etc/haproxy/certs/example.com.pem alpn h2,http/1.1
    default_backend app_backend
```

Alternatively, groups can be set per `bind` line using `curves X25519MLKEM768:X25519:prime256v1` (the global `ssl-default-bind-curves` directive is cleaner when it applies to all TLS frontends).

Validate the syntax before every reload:

```bash
/usr/sbin/haproxy -c -V -f /etc/haproxy/haproxy.cfg
```

Expected output: `Configuration file is valid`.

## 4. Post-deployment verification

### 4.1 Hybrid client (TLS 1.3 + X25519MLKEM768)

```bash
openssl s_client -connect example.com:443 -servername example.com -tls1_3 -groups X25519MLKEM768 </dev/null
```

In the lab (test 3):
- `Negotiated TLS1.3 group: X25519MLKEM768`
- `Protocol: TLSv1.3`
- `Peer signature type: ecdsa_secp256r1_sha256` (classical certificate signature)
- `Verify return code: 0 (ok)`

The default OpenSSL 3.5.10 client without `-groups` achieved the same result in the lab (test 4).

### 4.2 Classical fallback (X25519 and prime256v1) and TLS 1.2

```bash
openssl s_client -connect example.com:443 -servername example.com -tls1_3 -groups X25519 </dev/null
openssl s_client -connect example.com:443 -servername example.com -tls1_3 -groups prime256v1 </dev/null
openssl s_client -connect example.com:443 -servername example.com -tls1_2 </dev/null
```

In the lab (tests 5–7):
- `-groups X25519` → `Peer Temp Key: X25519, 253 bits` (no ML-KEM),
- `-groups prime256v1` → `Peer Temp Key: ECDH, prime256v1, 256 bits` (no ML-KEM),
- `-tls1_2` → `Protocol: TLSv1.2` (no ML-KEM).

### 4.3 `curl` client (HTTP/2)

```bash
curl -sS -v --http2 --curves X25519MLKEM768 https://example.com/
```

In the lab (`curl 8.14.1`, test 11): `SSL connection using TLSv1.3 / TLS_AES_256_GCM_SHA384 / X25519MLKEM768 / id-ecPublicKey` and `HTTP/2 200`.

### 4.4 Negative checks in the lab

- TLS 1.1 (`-tls1_1`): rejected by the server (`tlsv1 alert protocol version`, test 8).
- Disallowed group `secp384r1` (`-tls1_3 -groups secp384r1`): rejected by the server (`ssl/tls alert handshake failure`, test 9).
- Incomplete PEM bundle without the intermediate CA: `verify error:num=20:unable to get local issuer certificate` (test 10).

The full automated lab test can be run without root privileges via `bash lab/test.sh`; raw output is stored in [lab/logs/2026-12-22-test.log](lab/logs/2026-12-22-test.log).

## 5. Rollback

1. Explicitly set classical groups only:
   ```haproxy
   ssl-default-bind-curves X25519:prime256v1
   ```
   **Do not remove the `ssl-default-bind-curves` line:** without it, the OpenSSL 3.5 default list applies, which includes `X25519MLKEM768`. In the lab, a server without this directive negotiated `X25519MLKEM768` (test 12).
2. Validate the configuration (`/usr/sbin/haproxy -c -V -f /etc/haproxy/haproxy.cfg`) and reload the service (`sudo systemctl reload haproxy`, NOT VERIFIED).
3. Verify the rollback:
   ```bash
   openssl s_client -connect example.com:443 -servername example.com -tls1_3 -groups X25519MLKEM768:X25519 </dev/null
   ```
   In the lab after a live reload (`master-worker` + `SIGUSR2`, test 13), both the hybrid-capable client and the default client received `Peer Temp Key: X25519, 253 bits` with no ML-KEM negotiated.

## What was not tested in the lab (NOT VERIFIED)

- Service management via `systemd` (`systemctl reload haproxy`), `chroot /var/lib/haproxy`, `user haproxy` and forwarding traffic to a separate TCP/HTTP backend server (the lab ran unprivileged on `127.0.0.1` with an inline `http-request return`).
- Real IPv4/IPv6 addresses (`192.0.2.10`, `2001:db8::10`), network devices between client and server, ClientHello fragmentation and packet sizes.
- Outbound TLS to backends (`ssl-default-server-curves`), QUIC/HTTP/3, `crt-list`, OCSP stapling and reload with active long-lived connections under load.
- Browsers and clients other than OpenSSL 3.5.10 and curl 8.14.1; distributions, HAProxy versions or architectures other than Debian 13 (x86_64).

## Licence

Attribution: RUQA (https://pqc.metelescu.cz). Guide text is under CC BY 4.0 ([LICENSE](../../LICENSE)). Code and command snippets in code blocks, scripts and configuration examples are under MIT ([LICENSE-CODE](../../LICENSE-CODE)).
