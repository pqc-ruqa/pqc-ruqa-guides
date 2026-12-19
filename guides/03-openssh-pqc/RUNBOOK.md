# Runbook 3: hybridní postkvantová dohoda klíče v OpenSSH (mlkem768x25519-sha256)

> Jazyk: **CZ** · English: [RUNBOOK.en.md](RUNBOOK.en.md)
>
> Operační postup krok za krokem. Technická specifikace, úplný kontext a právní upozornění jsou v [README.md](README.md); tento runbook je neopakuje a platí pro něj stejné upozornění. Ověřené verze a datum: OpenSSH 10.0p2, OpenSSL 3.5.10, Debian 13 (x86_64), naposledy ověřeno 19. 12. 2026 – viz [VERIFIED.md](VERIFIED.md) a [lab/](lab/). Příkazy spouštějte jen proti serverům, které sami provozujete nebo k tomu máte svolení.
> Licence: texty [CC BY 4.0](../../LICENSE), příkazy a ukázky konfigurací [MIT](../../LICENSE-CODE).

## 1. Předpoklady (Pre-checks)

```bash
ssh -V
ssh -Q kex | grep -m5 -E 'mlkem|sntrup'
```

Očekáváno (lab): `OpenSSH_10.0p2 Debian-7+deb13u4, OpenSSL 3.5.10 1 Dec 2026` a ve výpisu `mlkem768x25519-sha256`. Bez něj je OpenSSH starší než 9.9 – viz [README.md](README.md), kap. 1.

## 2. Záloha (Backup)

Hlavní `sshd_config` se nemění; změna je jen nový drop-in soubor. Před změnou uložte výslednou hodnotu pro porovnání a nechte otevřenou stávající SSH relaci:

```bash
sudo sshd -T | grep -m1 '^kexalgorithms ' > kex-before.txt
```

Uložení výstupu do souboru nebylo součástí labu (NEOVĚŘENO).

## 3. Aplikace změny (Apply)

1. Vytvořte `/etc/ssh/sshd_config.d/10-pqc-kex.conf` (varianta s klasickou zálohou):
   ```text
   KexAlgorithms mlkem768x25519-sha256,sntrup761x25519-sha512@openssh.com,curve25519-sha256
   ```
   Varianta jen hybridní a pravidla pro OpenSSH 8.5–9.8: [README.md](README.md), kap. 2.
2. `sudo sshd -t` (bez výstupu = v pořádku).
3. `sudo sshd -T | grep -m1 '^kexalgorithms '`
4. `sudo systemctl reload ssh` (na některých distribucích `sshd`). Zápis drop-in souboru do `/etc/ssh/sshd_config.d/` ani `systemctl reload ssh` nebyly v labu testovány (NEOVĚŘENO).

## 4. Ověření + očekávaný výstup (Verify)

Z **nového** terminálu:

```bash
ssh -vv user@example.com true 2>&1 | grep -m5 'kex: algorithm:'
```

Očekáváno: `kex: algorithm: mlkem768x25519-sha256`. Teprve pak zavřete původní relaci. Laboratorní test (lokálně, bez práv roota): `bash lab/test.sh` ([lab/test.sh](lab/test.sh)); lab 12 PASS, 0 FAIL, návratový kód 0 ([VERIFIED.md](VERIFIED.md)).

## 5. Rollback (NEOVĚŘENO – `rm` ani `systemctl reload ssh` nebyly v labu testovány)

```bash
sudo rm /etc/ssh/sshd_config.d/10-pqc-kex.conf && sudo sshd -t && sudo systemctl reload ssh
```

Pak `sudo sshd -T | grep -m1 '^kexalgorithms '` porovnejte s `kex-before.txt` a z nového terminálu ověřte připojení příkazem z kroku 4.

## 6. Šablona záznamu do change logu (Change log template)

| Datum | Host | Verze | Výsledek ověření | Kdo provedl |
|---|---|---|---|---|
| YYYY-MM-DD HH:MM | `example.com` | OpenSSH 10.0p2 | … | … |
