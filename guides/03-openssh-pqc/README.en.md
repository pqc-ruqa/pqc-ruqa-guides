# Guide 3: hybrid post-quantum key exchange in OpenSSH (mlkem768x25519-sha256)

> **Last verified: 19 Dec 2026** · OpenSSH **10.0p2** (Debian 13) · details: [VERIFIED.md](VERIFIED.md)
> Česká verze: [README.md](README.md)
> Operational runbook: [RUNBOOK.en.md](RUNBOOK.en.md)
>
> **Notice.** This guide is an informational technical description of a procedure we tried in a lab on 19 Dec 2026 with OpenSSH 10.0p2. It is not an audit or professional advice. Texts, scripts and examples are provided without warranty of any kind and you use them at your own risk. Run the commands only against servers you operate yourself or are permitted to test. Results may differ on other versions or systems. This does not limit any liability that cannot be excluded by law.

## What this guide covers and what it does not

**Covers:** how to enable hybrid post-quantum key exchange (KEX) in OpenSSH on the server (`sshd_config`) and client (`ssh_config`), how to check the server configuration (`sshd -T`) and the algorithm actually negotiated (`ssh -vv`), and how to tell hybrid key exchange from classical-only (e.g. `curve25519-sha256`).

**Does not cover:** post-quantum signatures for host or user authentication. Host and user keys stay classical (Ed25519, ECDSA, RSA). Hybrid key exchange targets the harvest-now-decrypt-later risk for transmitted data, not future impersonation of the server.

## Algorithms by OpenSSH version

| Algorithm | Composition | Since OpenSSH | Default |
|---|---|---|---|
| `mlkem768x25519-sha256` | ML-KEM-768 (FIPS 203) + X25519 | 9.9 | yes from 10.0 |
| `sntrup761x25519-sha512@openssh.com` | Streamlined NTRU Prime 761 + X25519 (not FIPS 203) | 8.5 (default from 9.0) | yes in 9.0–9.9 |
| `sntrup761x25519-sha512` | same, name without suffix | 9.9 | – |
| `curve25519-sha256` | X25519 only (classical) | 7.4 | – |

Version data comes from the OpenSSH release notes; in the lab we ran only 10.0p2 (other versions NOT VERIFIED).

## 1. What your client and server support

```bash
ssh -V
ssh -Q kex | grep -m5 -E 'mlkem|sntrup'
```

If the output lacks `mlkem768x25519-sha256`, your OpenSSH is older than 9.9 and hybrid key exchange is only available via `sntrup761x25519-sha512@openssh.com` (OpenSSH 8.5–9.8).

## 2. Server configuration (drop-in file)

Do not overwrite the main `sshd_config`; create a separate file that is easy to remove. On Debian/Ubuntu the main configuration has `Include /etc/ssh/sshd_config.d/*.conf` at the top; for `KexAlgorithms` the first value found wins, so use a low number (`10-`) and check any earlier `*.conf` files with `sshd -T`.

`/etc/ssh/sshd_config.d/10-pqc-kex.conf` – variant with classical fallback (for older clients):

```text
KexAlgorithms mlkem768x25519-sha256,sntrup761x25519-sha512@openssh.com,curve25519-sha256
```

Hybrid-only variant (clients without PQC cannot connect):

```text
KexAlgorithms mlkem768x25519-sha256,sntrup761x25519-sha512@openssh.com
```

On OpenSSH 8.5–9.8 omit `mlkem768x25519-sha256` (the server would reject the configuration).

Procedure:

1. Keep your existing SSH session open (in case of a mistake).
2. Check syntax: `sudo sshd -t` (no output = OK).
3. Check the effective value: `sudo sshd -T | grep -m1 '^kexalgorithms '`
4. Reload: `sudo systemctl reload ssh` (on some distributions `sshd`).
5. From a **new** terminal try to connect (step 4). Only then close the original session.

**Rollback:** `sudo rm /etc/ssh/sshd_config.d/10-pqc-kex.conf && sudo sshd -t && sudo systemctl reload ssh`.

## 3. Client configuration

In `~/.ssh/config` (or `/etc/ssh/ssh_config.d/10-pqc-kex.conf`):

```text
Host example.com
    KexAlgorithms mlkem768x25519-sha256,sntrup761x25519-sha512@openssh.com,curve25519-sha256
```

## 4. Checking the algorithm actually negotiated

```bash
ssh -vv user@example.com true 2>&1 | grep -m5 'kex: algorithm:'
```

| Output | Meaning |
|---|---|
| `kex: algorithm: mlkem768x25519-sha256` | hybrid key exchange ML-KEM-768 + X25519 |
| `kex: algorithm: sntrup761x25519-sha512` (also with `@openssh.com`) | hybrid key exchange sntrup761 + X25519 |
| `kex: algorithm: curve25519-sha256`, `ecdh-sha2-*`, `diffie-hellman-*` | classical key exchange only, no PQC |
| `no matching key exchange method found` | client and server share no algorithm (e.g. server hybrid-only, client classical-only) |

Checking a classical client against the server: `ssh -vv -o KexAlgorithms=curve25519-sha256 user@example.com true 2>&1 | grep -m1 -E 'kex: algorithm:|no matching'`.

## 5. Lab test

[lab/test.sh](lab/test.sh) runs locally only (`127.0.0.1`, random port, no root, no changes in `/etc/ssh`): it creates a temporary Ed25519 host key, starts an unprivileged `sshd` (1) with `mlkem768x25519-sha256` only and (2) with hybrid algorithms plus classical fallback, and checks steps 1–4 including rejection of a classical-only client. Temporary files are deleted afterwards and the `sshd` process is stopped.

```bash
bash lab/test.sh            # or SSHD=/usr/sbin/sshd bash lab/test.sh
```

## Related

- [Guide 1: nginx with the hybrid group X25519MLKEM768](../01-nginx-x25519mlkem768/README.en.md)
- [Guide 2: checking hybrid key exchange X25519MLKEM768 and the certificate chain](../02-overeni-pqc-tls/README.en.md)
