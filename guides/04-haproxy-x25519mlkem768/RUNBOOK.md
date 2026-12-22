# Runbook 4: HAProxy s hybridní skupinou X25519MLKEM768

> Jazyk: **CZ** · English: [RUNBOOK.en.md](RUNBOOK.en.md)
>
> Operační postup krok za krokem. Technická specifikace, úplný kontext a právní upozornění jsou v [README.md](README.md); tento runbook je neopakuje a platí pro něj stejné upozornění. Ověřené verze a datum: OpenSSL 3.5.10, HAProxy 3.0.11-1+deb13u5, Debian 13 (x86_64), naposledy ověřeno 22. 12. 2026 – viz [VERIFIED.md](VERIFIED.md) a [lab/](lab/). Příkazy spouštějte jen proti serverům, které sami provozujete nebo k tomu máte svolení.
> Licence: texty [CC BY 4.0](../../LICENSE), příkazy a ukázky konfigurací [MIT](../../LICENSE-CODE).

## 1. Předpoklady (Pre-checks)

```bash
/usr/sbin/haproxy -vv | grep -E '^(HAProxy version|Running on OpenSSL)'
openssl version
```

Očekáváno (lab): `HAProxy version 3.0.11-1+deb13u5` a `Running on OpenSSL version : OpenSSL 3.5.10 1 Dec 2026`. Pokud HAProxy ještě není nainstalované, postupujte podle [README.md](README.md), kap. 1. Klient pro ověření potřebuje OpenSSL ≥ 3.5.

## 2. Záloha (Backup)

Před změnou zálohujte stávající konfiguraci (příkaz zálohy nebyl součástí labu – NEOVĚŘENO):

```bash
sudo cp -a /etc/haproxy/haproxy.cfg /etc/haproxy/haproxy.cfg.bak-YYYYMMDD
```

## 3. Aplikace změny (Apply)

1. Zkontrolujte PEM soubor pro `crt` (certifikát serveru + zprostředkující CA + soukromý klíč, práva `0600`; viz [README.md](README.md), kap. 2).
2. V sekci `global` v `/etc/haproxy/haproxy.cfg` nastavte (úplná ukázka: [lab/haproxy.cfg.example](lab/haproxy.cfg.example)):
   ```haproxy
   ssl-default-bind-curves X25519MLKEM768:X25519:prime256v1
   ssl-default-bind-options ssl-min-ver TLSv1.2 no-tls-tickets
   ```
3. Ověřte syntaxi a načtěte konfiguraci:
   ```bash
   /usr/sbin/haproxy -c -V -f /etc/haproxy/haproxy.cfg
   sudo systemctl reload haproxy
   ```
   Očekáváno u `haproxy -c -V`: `Configuration file is valid`. Poznámka: `systemctl reload haproxy` nebyl v labu testován (NEOVĚŘENO); v labu byl živý reload ověřen přes `master-worker` + `SIGUSR2`.

## 4. Ověření + očekávaný výstup (Verify)

```bash
openssl s_client -connect example.com:443 -servername example.com -tls1_3 -groups X25519MLKEM768 </dev/null
```

Očekáváno (lab): `Negotiated TLS1.3 group: X25519MLKEM768`, `Protocol: TLSv1.3`, `Peer signature type: ecdsa_secp256r1_sha256`, `Verify return code: 0 (ok)`.

```bash
openssl s_client -connect example.com:443 -servername example.com -tls1_3 -groups X25519 </dev/null
```

Očekáváno (lab): `Peer Temp Key: X25519, 253 bits` – klient bez hybridu se stále připojí.

Úplný laboratorní běh bez práv roota: `bash lab/test.sh` ([lab/test.sh](lab/test.sh)), výstup v [lab/logs/](lab/logs/).

## 5. Rollback

1. Obnovte zálohu `sudo cp -a /etc/haproxy/haproxy.cfg.bak-YYYYMMDD /etc/haproxy/haproxy.cfg` (NEOVĚŘENO), nebo v sekci `global` nastavte výslovně pouze klasické skupiny:
   ```haproxy
   ssl-default-bind-curves X25519:prime256v1
   ```
   **Řádek `ssl-default-bind-curves` neodstraňujte:** bez něj platí výchozí seznam OpenSSL 3.5, který hybrid obsahuje (lab, test 12).
2. Ověřte konfiguraci a proveďte reload:
   ```bash
   /usr/sbin/haproxy -c -V -f /etc/haproxy/haproxy.cfg
   sudo systemctl reload haproxy
   ```
   (`systemctl reload haproxy` NEOVĚŘENO; v labu ověřen živý reload přes `SIGUSR2`, test 13.)
3. Ověřte návrat:
   ```bash
   openssl s_client -connect example.com:443 -servername example.com -tls1_3 -groups X25519MLKEM768:X25519 </dev/null
   ```
   Očekáváno (lab, test 13): `Peer Temp Key: X25519, 253 bits`, bez `MLKEM`.

## 6. Šablona záznamu do change logu (Change log template)

| Datum | Host | Verze | Výsledek ověření | Kdo provedl |
|---|---|---|---|---|
| YYYY-MM-DD HH:MM | `example.com` | OpenSSL 3.5.10, HAProxy 3.0.11-1+deb13u5 | … | … |
