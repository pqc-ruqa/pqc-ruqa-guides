# Guide 2: checking the hybrid key exchange X25519MLKEM768 and the certificate chain

> **Last verified: 19 Dec 2026** · OpenSSL **3.5.10** · details: [VERIFIED.md](VERIFIED.md)
> Česká verze: [README.md](README.md)
> Operational runbook: [RUNBOOK.en.md](RUNBOOK.en.md)
>
> **Notice.** This guide is an indicative technical description of a procedure we tried in a lab on 19 Dec 2026 with OpenSSL 3.5.10. It is not an audit or professional advice. Texts, scripts and examples are provided without warranty of any kind and you use them at your own risk. Run the commands only against servers you operate or are permitted to test. Results may differ on other versions or systems. This does not affect liability that cannot be excluded by law.

## What this guide covers and what it does not

**Covers:** how to use `openssl s_client` from the command line to find out (1) which key exchange group the server negotiated in TLS 1.3, the hybrid **X25519MLKEM768** or a classical one, and (2) which key and signature algorithms each certificate in the chain uses (leaf → intermediate CA → root CA).

**Does not cover:** server configuration (see [guide 1](../01-nginx-x25519mlkem768/README.en.md)), protocols other than TLS 1.3 over TCP, or an assessment of the whole server configuration.

## Two separate signals

| Signal | What it tells you | Where you see it |
|---|---|---|
| Key exchange group | how the session's shared key was established; the hybrid X25519MLKEM768 combines X25519 and ML-KEM-768 | `Negotiated TLS1.3 group`, `Peer Temp Key` / `Server Temp Key` |
| Certificates and signatures in the chain | how the server and the certificate authorities prove identity; today typically ECDSA P-256 or RSA | `Peer signature type`, `openssl x509 -text` output of each certificate |

The hybrid key exchange affects only the first row. The server certificate and the CA certificates may stay classical (e.g. ECDSA P-256 or RSA 2048/3072/4096), and server authentication is then not post-quantum. That is why it helps to read the two signals separately: "hybrid negotiated" does not mean "post-quantum chain".

## Prerequisites

- **OpenSSL ≥ 3.5** on the client side (ML-KEM is built in). Check `openssl version`. Only 3.5.10 is tested in the lab.
- A server you operate, here `example.com` (IPv4 `192.0.2.10`, IPv6 `2001:db8::10`).

## 1. Hybrid group

```bash
openssl s_client -connect example.com:443 -servername example.com -verify_hostname example.com \
  -tls1_3 -groups X25519MLKEM768 </dev/null 2>&1 \
  | grep -E "Protocol|Negotiated TLS1.3 group|Peer Temp Key|Server Temp Key|Peer signature type|Verify return code"
```

Expected result if the server offers the hybrid:

```text
Negotiated TLS1.3 group: X25519MLKEM768
Protocol: TLSv1.3
Verify return code: 0 (ok)
```

If the server does not offer the hybrid and the client offers only `X25519MLKEM768`, the connection ends with `handshake failure`. For the hybrid group OpenSSL 3.5 may not print `Server Temp Key` / `Peer Temp Key`; `Negotiated TLS1.3 group` is what counts.

You can also give an address directly: `-connect 192.0.2.10:443` or `-connect '[2001:db8::10]:443'` (always with `-servername example.com`).

## 2. Checking the fallback to a classical group

```bash
openssl s_client -connect example.com:443 -servername example.com \
  -tls1_3 -groups X25519 </dev/null 2>&1 | grep -E "Negotiated TLS1.3 group|Peer Temp Key"
```

Expected: `X25519` and no `MLKEM`. This shows that a client without the hybrid group still connects to the server.

## 3. Certificate chain and CA keys

```bash
openssl s_client -connect example.com:443 -servername example.com -showcerts </dev/null 2>/dev/null \
  | awk '/-----BEGIN CERTIFICATE-----/{n++; f="cert-" n ".pem"; p=1} p{print > f} /-----END CERTIFICATE-----/{p=0; close(f)}'

for f in cert-*.pem; do
  echo "== $f"
  openssl x509 -in "$f" -noout -subject -issuer
  openssl x509 -in "$f" -noout -text \
    | grep -m5 -E "Signature Algorithm|Public Key Algorithm|Public-Key:|ASN1 OID|NIST CURVE"
done
```

`cert-1.pem` is the server (leaf) certificate, the others are intermediate CAs. The server usually does not send the root CA; you find it in the client's trusted CA store (the `issuer` line of the last certificate).

How to read the output:

| Output | Meaning |
|---|---|
| `Public Key Algorithm: id-ecPublicKey` + `ASN1 OID: prime256v1` / `NIST CURVE: P-256` | ECDSA P-256 key |
| `ASN1 OID: secp384r1` / `NIST CURVE: P-384` | ECDSA P-384 key |
| `Public Key Algorithm: rsaEncryption` + `Public-Key: (2048 bit)` / `(3072 bit)` / `(4096 bit)` | RSA key of the given size |
| `Signature Algorithm: ecdsa-with-SHA256` | the issuer signed the certificate with an ECDSA key |
| `Signature Algorithm: sha256WithRSAEncryption` | the issuer signed the certificate with an RSA key |

Note: `Signature Algorithm` of a certificate describes the key of the **issuer** (one level up), `Public Key Algorithm` the key of the **certificate itself**. An intermediate CA with an ECDSA P-256 key can therefore be signed by a root CA with an RSA key.

Check that the chain is complete (save the root CA as `root.pem`):

```bash
openssl verify -show_chain -CAfile root.pem -untrusted cert-2.pem cert-1.pem
```

## 4. Browsers

Current Chrome and Edge offer X25519MLKEM768 by default; this is a policy of the browser vendor, not a standard, and it may change. We did not test the behaviour of a specific browser version in the lab (NOT VERIFIED).

## 5. Lab test

[lab/test.sh](lab/test.sh) runs locally only (`127.0.0.1`, random port, no external network): it creates a temporary chain root CA RSA 3072 → intermediate CA ECDSA P-256 → leaf ECDSA P-256 for `example.com`, starts `openssl s_server` with the groups `X25519MLKEM768:X25519` and checks steps 1–3. Temporary files are deleted at the end.

```bash
bash lab/test.sh            # or OPENSSL=/opt/openssl-3.5.10/bin/openssl bash lab/test.sh
```

## Related

- [Guide 1: nginx with the hybrid group X25519MLKEM768](../01-nginx-x25519mlkem768/README.en.md)
