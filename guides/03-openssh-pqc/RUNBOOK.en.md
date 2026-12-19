# Runbook 3: hybrid post-quantum key exchange in OpenSSH (mlkem768x25519-sha256)

> Language: **EN** · Česky: [RUNBOOK.md](RUNBOOK.md)
>
> Step-by-step operational procedure. The technical specification, full context and legal notice are in [README.en.md](README.en.md); this runbook does not repeat them and the same notice applies to it. Verified versions and date: OpenSSH 10.0p2, OpenSSL 3.5.10, Debian 13 (x86_64), last verified 19 December 2026 – see [VERIFIED.md](VERIFIED.md) and [lab/](lab/). Run the commands only against servers you operate yourself or are permitted to test.
> License: texts [CC BY 4.0](../../LICENSE), commands and configuration examples [MIT](../../LICENSE-CODE).

## 1. Pre-checks

```bash
ssh -V
ssh -Q kex | grep -m5 -E 'mlkem|sntrup'
```

Expected (lab): `OpenSSH_10.0p2 Debian-7+deb13u4, OpenSSL 3.5.10 1 Dec 2026` and `mlkem768x25519-sha256` in the list. Without it, OpenSSH is older than 9.9 – see [README.en.md](README.en.md), section 1.

## 2. Backup

The main `sshd_config` is not changed; the change is only a new drop-in file. Before the change, save the effective value for comparison and keep the existing SSH session open:

```bash
sudo sshd -T | grep -m1 '^kexalgorithms ' > kex-before.txt
```

Saving the output to a file was not part of the lab run (NOT VERIFIED).

## 3. Apply

1. Create `/etc/ssh/sshd_config.d/10-pqc-kex.conf` (variant with classical fallback):
   ```text
   KexAlgorithms mlkem768x25519-sha256,sntrup761x25519-sha512@openssh.com,curve25519-sha256
   ```
   Hybrid-only variant and rules for OpenSSH 8.5–9.8: [README.en.md](README.en.md), section 2.
2. `sudo sshd -t` (no output = OK).
3. `sudo sshd -T | grep -m1 '^kexalgorithms '`
4. `sudo systemctl reload ssh` (`sshd` on some distributions). Writing the drop-in file to `/etc/ssh/sshd_config.d/` and `systemctl reload ssh` were not tested in the lab (NOT VERIFIED).

## 4. Verify (expected output)

From a **new** terminal:

```bash
ssh -vv user@example.com true 2>&1 | grep -m5 'kex: algorithm:'
```

Expected: `kex: algorithm: mlkem768x25519-sha256`. Only then close the original session. Lab test (local, without root): `bash lab/test.sh` ([lab/test.sh](lab/test.sh)); lab 12 PASS, 0 FAIL, exit code 0 ([VERIFIED.md](VERIFIED.md)).

## 5. Rollback (NOT VERIFIED – `rm` and `systemctl reload ssh` were not tested in the lab)

```bash
sudo rm /etc/ssh/sshd_config.d/10-pqc-kex.conf && sudo sshd -t && sudo systemctl reload ssh
```

Then compare `sudo sshd -T | grep -m1 '^kexalgorithms '` with `kex-before.txt` and check the connection from a new terminal with the command from step 4.

## 6. Change log template

| Date | Host | Version | Verification result | Performed by |
|---|---|---|---|---|
| YYYY-MM-DD HH:MM | `example.com` | OpenSSH 10.0p2 | … | … |
