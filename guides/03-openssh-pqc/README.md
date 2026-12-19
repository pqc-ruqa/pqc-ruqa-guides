# Návod 3: hybridní postkvantová dohoda klíče v OpenSSH (mlkem768x25519-sha256)

> **Naposledy ověřeno: 19. 12. 2026** · OpenSSH **10.0p2** (Debian 13) · podrobnosti: [VERIFIED.md](VERIFIED.md)
> English version: [README.en.md](README.en.md)
> Operační runbook: [RUNBOOK.md](RUNBOOK.md)
>
> **Upozornění.** Tento návod je orientační technický popis postupu, který jsme 19. 12. 2026 vyzkoušeli v laboratoři s OpenSSH 10.0p2. Není to audit ani odborné poradenství. Texty, skripty a příklady se poskytují bez záruky jakéhokoli druhu a jejich použití je na vaše vlastní riziko. Příkazy spouštějte jen proti serverům, které sami provozujete nebo k tomu máte svolení. Na jiných verzích nebo systémech může být výsledek jiný. Tím není dotčena odpovědnost, kterou podle zákona nelze vyloučit.

## Co návod řeší a co ne

**Řeší:** jak v OpenSSH zapnout hybridní postkvantovou dohodu klíče (KEX) na serveru (`sshd_config`) i klientovi (`ssh_config`), jak ověřit konfiguraci serveru (`sshd -T`) a skutečně dohodnutý algoritmus (`ssh -vv`) a jak odlišit hybridní dohodu klíče od čistě klasické (např. `curve25519-sha256`).

**Neřeší:** postkvantové podpisy pro ověření hostitele nebo uživatele. Klíče hostitele i uživatelů zůstávají klasické (Ed25519, ECDSA, RSA). Hybridní dohoda klíče cílí na riziko „sesbírat teď, dešifrovat později“ (harvest-now-decrypt-later) u přenášených dat, ne na podvržení identity serveru v budoucnu.

## Algoritmy podle verze OpenSSH

| Algoritmus | Složení | Od verze OpenSSH | Výchozí |
|---|---|---|---|
| `mlkem768x25519-sha256` | ML-KEM-768 (FIPS 203) + X25519 | 9.9 | ano od 10.0 |
| `sntrup761x25519-sha512@openssh.com` | Streamlined NTRU Prime 761 + X25519 (není FIPS 203) | 8.5 (výchozí od 9.0) | ano v 9.0–9.9 |
| `sntrup761x25519-sha512` | totéž, název bez přípony | 9.9 | – |
| `curve25519-sha256` | jen X25519 (klasická) | 7.4 | – |

Údaje o verzích vycházejí z poznámek k vydání OpenSSH; v labu jsme spustili jen 10.0p2 (ostatní verze NEOVĚŘENO).

## 1. Co umí váš klient a server

```bash
ssh -V
ssh -Q kex | grep -m5 -E 'mlkem|sntrup'
```

Pokud výstup neobsahuje `mlkem768x25519-sha256`, máte OpenSSH starší než 9.9 a hybridní dohodu klíče lze mít jen přes `sntrup761x25519-sha512@openssh.com` (OpenSSH 8.5–9.8).

## 2. Nastavení serveru (drop-in soubor)

Nepřepisujte hlavní `sshd_config`; vytvořte samostatný soubor, který jde snadno odebrat. Na Debianu/Ubuntu hlavní konfigurace obsahuje `Include /etc/ssh/sshd_config.d/*.conf` na začátku; u `KexAlgorithms` platí první nalezená hodnota, proto použijte nízké číslo (`10-`) a případné dřívější soubory `*.conf` ověřte přes `sshd -T`.

`/etc/ssh/sshd_config.d/10-pqc-kex.conf` – varianta s klasickou zálohou (pro starší klienty):

```text
KexAlgorithms mlkem768x25519-sha256,sntrup761x25519-sha512@openssh.com,curve25519-sha256
```

Varianta jen hybridní (klienti bez PQC se nepřipojí):

```text
KexAlgorithms mlkem768x25519-sha256,sntrup761x25519-sha512@openssh.com
```

Na OpenSSH 8.5–9.8 vynechte `mlkem768x25519-sha256` (server by konfiguraci odmítl).

Postup:

1. Nechte otevřenou stávající SSH relaci (pro případ chyby).
2. Zkontrolujte syntaxi: `sudo sshd -t` (bez výstupu = v pořádku).
3. Ověřte výslednou hodnotu: `sudo sshd -T | grep -m1 '^kexalgorithms '`
4. Načtěte konfiguraci: `sudo systemctl reload ssh` (na některých distribucích `sshd`).
5. Z **nového** terminálu se zkuste připojit (bod 4). Teprve pak zavřete původní relaci.

**Návrat zpět:** `sudo rm /etc/ssh/sshd_config.d/10-pqc-kex.conf && sudo sshd -t && sudo systemctl reload ssh`.

## 3. Nastavení klienta

V `~/.ssh/config` (nebo `/etc/ssh/ssh_config.d/10-pqc-kex.conf`):

```text
Host example.com
    KexAlgorithms mlkem768x25519-sha256,sntrup761x25519-sha512@openssh.com,curve25519-sha256
```

## 4. Ověření skutečně dohodnutého algoritmu

```bash
ssh -vv user@example.com true 2>&1 | grep -m5 'kex: algorithm:'
```

| Výstup | Význam |
|---|---|
| `kex: algorithm: mlkem768x25519-sha256` | hybridní dohoda klíče ML-KEM-768 + X25519 |
| `kex: algorithm: sntrup761x25519-sha512` (i s `@openssh.com`) | hybridní dohoda klíče sntrup761 + X25519 |
| `kex: algorithm: curve25519-sha256`, `ecdh-sha2-*`, `diffie-hellman-*` | jen klasická dohoda klíče, bez PQC |
| `no matching key exchange method found` | klient a server nemají společný algoritmus (např. server jen hybridní, klient jen klasický) |

Ověření klasického klienta proti serveru: `ssh -vv -o KexAlgorithms=curve25519-sha256 user@example.com true 2>&1 | grep -m1 -E 'kex: algorithm:|no matching'`.

## 5. Laboratorní test

[lab/test.sh](lab/test.sh) běží jen lokálně (`127.0.0.1`, náhodný port, bez práv roota, bez změn v `/etc/ssh`): vytvoří dočasný klíč hostitele Ed25519, spustí neprivilegovaný `sshd` (1) jen s `mlkem768x25519-sha256` a (2) s hybridními algoritmy a klasickou zálohou a ověří body 1–4 včetně odmítnutí čistě klasického klienta. Dočasné soubory se po doběhu smažou a proces `sshd` se ukončí.

```bash
bash lab/test.sh            # nebo SSHD=/usr/sbin/sshd bash lab/test.sh
```

## Související

- [Návod 1: nginx s hybridní skupinou X25519MLKEM768](../01-nginx-x25519mlkem768/README.md)
- [Návod 2: ověření hybridní dohody klíče X25519MLKEM768 a řetězce certifikátů](../02-overeni-pqc-tls/README.md)
