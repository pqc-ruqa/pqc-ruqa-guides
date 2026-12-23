# Návod 4: HAProxy s hybridní skupinou X25519MLKEM768

> **Naposledy ověřeno: 22. 12. 2026** · OpenSSL **3.5.10** · HAProxy **3.0.11** (`3.0.11-1+deb13u5`, větev LTS 3.0) · Debian 13 (trixie, 13.8), x86_64 · podrobnosti: [VERIFIED.md](VERIFIED.md)
> English version: [README.en.md](README.en.md)
> Operační runbook: [RUNBOOK.md](RUNBOOK.md)
>
> **Upozornění.** Tento návod je orientační technický popis postupu, který jsme 22. 12. 2026 vyzkoušeli v laboratoři s OpenSSL 3.5.10, HAProxy 3.0.11-1+deb13u5 a Debianem 13 (x86_64). Není to audit ani odborné poradenství. Texty, skripty a příklady se poskytují bez záruky jakéhokoli druhu a jejich použití je na vaše vlastní riziko. Před nasazením na ostrý provoz je vyzkoušejte v testovacím prostředí a zálohujte stávající konfiguraci. Na jiných verzích nebo systémech může být výsledek jiný. Tím není dotčena odpovědnost, kterou podle zákona nelze vyloučit.

## Co návod řeší a co ne

**Řeší:** nastavení HAProxy jako TLS 1.3 reverzní proxy tak, aby nabízela hybridní skupinu pro dohodu klíče **X25519MLKEM768** (X25519 + ML-KEM-768, RFC 10024, Proposed Standard, srpen 2026) se zachováním klasické zálohy (`X25519`, `prime256v1`), a ověření výsledku pomocí `openssl s_client` a `curl`, včetně kontroly řetězce certifikátů a návratu zpět (rollbacku).

**Neřeší – důležité omezení:**

- Hybridní skupina chrání **pouze dohodu klíče**. **Certifikát serveru a jeho podpis zůstávají klasické** (v labu ECDSA P-256). Ověření identity serveru tím tedy postkvantové není.
- TLS 1.2 hybridní skupinu nedostane. Dostane ji jen TLS 1.3.
- Hybrid se použije jen tehdy, když ho umí i klient. Jinak se dohodne klasická skupina (`X25519`, `prime256v1`).
- Návod se zaměřuje na příchozí TLS terminaci (`bind`, tj. `ssl-default-bind-curves`). Odchozí TLS spojení na backend (`ssl-default-server-curves`) ani QUIC/HTTP/3 nepokrývá (NEOVĚŘENO).
- Návod je orientační a není audit ani záruka. Použití je na vaše vlastní riziko; před nasazením na ostrý provoz ho vyzkoušejte mimo ostrý provoz (viz upozornění nahoře). Na jiném systému nebo s jinými verzemi může být výsledek jiný.

## Předpoklady

- **OpenSSL ≥ 3.5.** ML-KEM je v něm přímo, nepotřebujete žádného dalšího poskytovatele. V labu je testováno jen `OpenSSL 3.5.10` (`libssl3t64 3.5.10-1~deb13u1`).
- **HAProxy musí běžet nad OpenSSL ≥ 3.5.** Na Debianu 13 (trixie) to splňuje přímo distribuční balíček `haproxy` (`3.0.11-1+deb13u5`, větev LTS 3.0) — ruční kompilace ze zdrojových kódů není na Debianu 13 nutná. Zkontrolujte `haproxy -vv`: řádek `Running on OpenSSL version` musí uvádět verzi 3.5 nebo vyšší.
- Klient pro ověření potřebuje OpenSSL ≥ 3.5 (`openssl version`) nebo `curl` slinkovaný s OpenSSL ≥ 3.5 (v labu `curl 8.14.1`).
- Před nasazením ověřte, zda v repozitáři vaší distribuce už nevyšla novější aktualizace balíčků `haproxy` a `openssl`.

## 1. Instalace a kontrola verzí (Debian 13)

Na Debianu 13 (trixie) nainstalujte distribuční balíček:

```bash
sudo apt-get update
sudo apt-get install -y haproxy
```

Ověřte verze HAProxy a knihovny OpenSSL:

```bash
/usr/sbin/haproxy -vv | grep -E '^(HAProxy version|Status:|Built with OpenSSL|Running on OpenSSL)'
openssl version
```

Výstup v labu:

```text
HAProxy version 3.0.11-1+deb13u5 2026/11/18 - https://haproxy.org/
Status: long-term supported branch - will stop receiving fixes around Q2 2029.
Built with OpenSSL version : OpenSSL 3.5.7 9 Jun 2026
Running on OpenSSL version : OpenSSL 3.5.10 1 Dec 2026
OpenSSL 3.5.10 1 Dec 2026 (Library: OpenSSL 3.5.10 1 Dec 2026)
```

Poznámka: v Debianu 13 může být binárka `haproxy` v `/usr/sbin/haproxy`, který nebývá v `PATH` běžného uživatele.

## 2. Příprava PEM souboru pro HAProxy

HAProxy očekává v parametru `crt` jeden soubor PEM, který obsahuje v tomto pořadí:
1. certifikát serveru (leaf),
2. zprostředkující certifikáty CA (intermediate, bez kořenové CA),
3. soukromý klíč serveru.

```bash
umask 077
cat server.pem inter.pem privkey.pem > /etc/haproxy/certs/example.com.pem
chmod 600 /etc/haproxy/certs/example.com.pem
```

Pokud v PEM souboru chybí zprostředkující certifikát, klienti řetězec neověří (v labu test 10: `verify error:num=20:unable to get local issuer certificate`).

## 3. Konfigurace HAProxy

Úplný ukázkový soubor s vyhrazenými adresami (RFC 5737 / RFC 3849) je v [lab/haproxy.cfg.example](lab/haproxy.cfg.example). Klíčové direktivy v sekci `global` a `frontend`:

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

Alternativně lze skupiny nastavit pouze pro konkrétní řádek `bind` parametrem `curves X25519MLKEM768:X25519:prime256v1` (globální nastavení `ssl-default-bind-curves` je přehlednější, pokud platí pro všechny TLS frontendy).

Před každým načtením konfigurace ověřte syntaxi:

```bash
/usr/sbin/haproxy -c -V -f /etc/haproxy/haproxy.cfg
```

Očekávaný výstup: `Configuration file is valid`.

## 4. Ověření po nasazení

### 4.1 Hybridní klient (TLS 1.3 + X25519MLKEM768)

```bash
openssl s_client -connect example.com:443 -servername example.com -tls1_3 -groups X25519MLKEM768 </dev/null
```

V labu (test 3):
- `Negotiated TLS1.3 group: X25519MLKEM768`
- `Protocol: TLSv1.3`
- `Peer signature type: ecdsa_secp256r1_sha256` (klasický podpis certifikátu)
- `Verify return code: 0 (ok)`

Stejného výsledku dosáhl v labu i výchozí klient OpenSSL 3.5.10 bez přepínače `-groups` (test 4).

### 4.2 Klasický fallback (X25519 a prime256v1) a TLS 1.2

```bash
openssl s_client -connect example.com:443 -servername example.com -tls1_3 -groups X25519 </dev/null
openssl s_client -connect example.com:443 -servername example.com -tls1_3 -groups prime256v1 </dev/null
openssl s_client -connect example.com:443 -servername example.com -tls1_2 </dev/null
```

V labu (testy 5–7):
- `-groups X25519` → `Peer Temp Key: X25519, 253 bits` (bez ML-KEM),
- `-groups prime256v1` → `Peer Temp Key: ECDH, prime256v1, 256 bits` (bez ML-KEM),
- `-tls1_2` → `Protocol: TLSv1.2` (bez ML-KEM).

### 4.3 Klient `curl` (HTTP/2)

```bash
curl -sS -v --http2 --curves X25519MLKEM768 https://example.com/
```

V labu (`curl 8.14.1`, test 11): `SSL connection using TLSv1.3 / TLS_AES_256_GCM_SHA384 / X25519MLKEM768 / id-ecPublicKey` a `HTTP/2 200`.

### 4.4 Negativní kontroly v labu

- TLS 1.1 (`-tls1_1`): server spojení odmítl (`tlsv1 alert protocol version`, test 8).
- Nepovolená skupina `secp384r1` (`-tls1_3 -groups secp384r1`): server spojení odmítl (`ssl/tls alert handshake failure`, test 9).
- Neúplný PEM soubor bez zprostředkující CA: `verify error:num=20:unable to get local issuer certificate` (test 10).

Úplný automatický laboratorní test lze spustit bez práv roota příkazem `bash lab/test.sh`; surový výstup běhu je v [lab/logs/2026-12-22-test.log](lab/logs/2026-12-22-test.log).

## 5. Návrat zpět (rollback)

1. Nastavte výslovně pouze klasické skupiny:
   ```haproxy
   ssl-default-bind-curves X25519:prime256v1
   ```
   **Řádek `ssl-default-bind-curves` neodstraňujte:** bez něj platí výchozí seznam OpenSSL 3.5, který hybrid `X25519MLKEM768` obsahuje. V labu server bez této direktivy dohodl `X25519MLKEM768` (test 12).
2. Ověřte konfiguraci (`/usr/sbin/haproxy -c -V -f /etc/haproxy/haproxy.cfg`) a proveďte reload služby (`sudo systemctl reload haproxy`, NEOVĚŘENO).
3. Ověřte návrat:
   ```bash
   openssl s_client -connect example.com:443 -servername example.com -tls1_3 -groups X25519MLKEM768:X25519 </dev/null
   ```
   V labu po živém reloadu (`master-worker` + `SIGUSR2`, test 13) dostal hybridní klient i výchozí klient `Peer Temp Key: X25519, 253 bits` a žádný ML-KEM se nedohodl.

## Co v labu nebylo zkoušeno (NEOVĚŘENO)

- Správa přes `systemd` (`systemctl reload haproxy`), `chroot /var/lib/haproxy`, `user haproxy` a směrování provozu na samostatný TCP/HTTP backend server (lab používal neprivilegovaný režim na `127.0.0.1` s interní odpovědí `http-request return`).
- Reálné IPv4/IPv6 adresy (`192.0.2.10`, `2001:db8::10`), síťové prvky mezi klientem a serverem, fragmentace ClientHello a velikost paketů.
- Odchozí TLS spojení na backend (`ssl-default-server-curves`), QUIC/HTTP/3, `crt-list`, OCSP stapling a reload s aktivními dlouhotrvajícími spojeními pod zátěží.
- Prohlížeče a klienti mimo OpenSSL 3.5.10 a curl 8.14.1; jiné distribuce, verze HAProxy nebo architektury než Debian 13 (x86_64).

## Licence

Autor / uvedení autorství: RUQA (https://pqc.metelescu.cz). Text návodu je pod CC BY 4.0 ([LICENSE](../../LICENSE)). Úryvky kódu a příkazů v blocích kódu, skripty a ukázkové konfigurace jsou pod MIT ([LICENSE-CODE](../../LICENSE-CODE)).
