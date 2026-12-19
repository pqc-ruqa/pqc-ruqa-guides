# VERIFIED – guide 3 (hybrid post-quantum key exchange in OpenSSH)

Last verified / Naposledy ověřeno: **2026-12-19** (lab run 11:15 SEČ = 10:15 UTC)

**Česky:** Naposledy ověřeno 19. 12. 2026. Výsledek: `lab/test.sh` prošel celý, 12 kontrol PASS, 0 FAIL, návratový kód 0. Verze: OpenSSH 10.0p2 (klient i server), OpenSSL 3.5.10, Debian 13 (x86_64), bash 5.2.37. Co nebylo zkoušeno, je uvedeno níže.

| Item / Položka | Value / Hodnota |
|---|---|
| OpenSSH client | `ssh -V`: `OpenSSH_10.0p2 Debian-7+deb13u4, OpenSSL 3.5.10 1 Dec 2026` |
| OpenSSH server | Debian package `openssh-server 1:10.0p1-7+deb13u4` (binary reports `OpenSSH_10.0p2 Debian-7+deb13u4`), unpacked without installation (`dpkg-deb -x`, with `libwtmpdb0`) and run as an unprivileged user / server rozbalen bez instalace a spuštěn bez práv roota |
| `ssh -Q kex` PQC | `sntrup761x25519-sha512`, `sntrup761x25519-sha512@openssh.com`, `mlkem768x25519-sha256` |
| Base | Debian GNU/Linux 13 (trixie), x86_64 |
| Shell | GNU bash 5.2.37 |
| How it ran / Jak běželo | `sshd -D -e` on `127.0.0.1`, random port 30000–49999, `StrictModes no`, `UsePAM no`, password auth off, throw-away Ed25519 host and user keys in a `mktemp -d` directory removed on exit; clients via `ssh -vv` on the same machine. No external network, no change to `/etc/ssh`. / Jen lokálně, bez externí sítě. |
| Command / Příkaz | `SSHD=<unpacked>/usr/sbin/sshd LD_LIBRARY_PATH=<unpacked>/usr/lib/x86_64-linux-gnu bash lab/test.sh` → exit code 0 |

## Result / Výsledek

`lab/test.sh`: **ALL PASS**, 12 PASS, 0 FAIL (exit code 0).

Checked / Ověřeno:
- Client OpenSSH ≥ 9.9; `ssh -Q kex` lists `mlkem768x25519-sha256` and `sntrup761x25519-sha512`.
- (1) Server `KexAlgorithms mlkem768x25519-sha256` only: `sshd -T` → `kexalgorithms mlkem768x25519-sha256`; client → `kex: algorithm: mlkem768x25519-sha256`, remote command ran (public-key login); classical client `curve25519-sha256` → `kex: algorithm: (no match)` / `no matching key exchange method found` (rejected).
- (2) Server `mlkem768x25519-sha256,sntrup761x25519-sha512,sntrup761x25519-sha512@openssh.com,curve25519-sha256`: `sshd -T` shows this order; client `mlkem768x25519-sha256,curve25519-sha256` → `mlkem768x25519-sha256`; client `sntrup761x25519-sha512` → `sntrup761x25519-sha512`; classical client → `curve25519-sha256`, not classified as PQC.

## Not verified / Neověřeno

- OpenSSH 8.5–9.8 and 9.9 (version data in the README come from OpenSSH release notes only). / Starší verze NEOVĚŘENO.
- `systemctl reload` of a system `sshd` and the drop-in file in `/etc/ssh/sshd_config.d/` (lab used its own config file). / NEOVĚŘENO.
- Other SSH implementations (PuTTY, libssh, Dropbear, Go x/crypto/ssh). / NEOVĚŘENO.
