# VERIFIED – guide 2 (checking X25519MLKEM768 and the certificate chain)

Last verified / Naposledy ověřeno: **2026-12-19** (lab run 09:55–09:57 SEČ = 08:55–08:57 UTC)

**Česky:** Naposledy ověřeno 19. 12. 2026. Výsledek: `lab/test.sh` prošel celý, 12 kontrol PASS, 0 FAIL, návratový kód 0. Verze: OpenSSL 3.5.10, Debian 13 (x86_64), bash 5.2.37. Co nebylo zkoušeno, je uvedeno níže.

| Item / Položka | Value / Hodnota |
|---|---|
| OpenSSL (server and client) | 3.5.10 (1 Dec 2026), Debian package (`openssl version`: `OpenSSL 3.5.10 1 Dec 2026 (Library: OpenSSL 3.5.10 1 Dec 2026)`) |
| Base | Debian GNU/Linux 13 (trixie), x86_64 |
| Shell | GNU bash 5.2.37 |
| How it ran / Jak běželo | `openssl s_server` on `127.0.0.1` with a random port in 30000–49999, groups `X25519MLKEM768:X25519`, TLS 1.3 only; clients via `openssl s_client` on the same machine. No external network used. / Jen lokálně, bez externí sítě. |
| Certificates | Throw-away chain generated at test time in a `mktemp -d` directory removed on exit: lab root CA RSA 3072 (`sha256WithRSAEncryption`) → lab intermediate CA ECDSA P-256 (`prime256v1`, signed by RSA) → leaf ECDSA P-256 for `example.com` (`ecdsa-with-SHA256`); private keys mode `-rw-------`; nothing stored in the repository |

## Result / Výsledek

`lab/test.sh`: **ALL PASS**, 12 PASS, 0 FAIL (exit code 0).

Checked / Ověřeno:
- OpenSSL ≥ 3.5; lab chain verifies with `openssl verify`.
- (a) Client `-groups X25519MLKEM768` → `Negotiated TLS1.3 group: X25519MLKEM768`, `Protocol: TLSv1.3`, `Peer signature type: ecdsa_secp256r1_sha256`, `Verify return code: 0 (ok)`.
- (b) Client `-groups X25519` → `Peer Temp Key: X25519, 253 bits`, no MLKEM.
- (c) `-showcerts` → 2 certificates sent; leaf and intermediate recognised as `id-ecPublicKey 256 bit prime256v1`, intermediate signed with `sha256WithRSAEncryption`; root (from the local file) `rsaEncryption 3072 bit`.
- The test output contains no hostname of the lab machine (checked with `grep -ciF "$(hostname)"` → 0).

## Not verified / Neověřeno

- Behaviour of browsers (Chrome, Edge) / chování prohlížečů.
- Servers on the internet, other OpenSSL versions than 3.5.10, other operating systems.
- RSA 2048/4096 and ECDSA P-384 chains (only described in the README; the lab uses RSA 3072 and ECDSA P-256).
