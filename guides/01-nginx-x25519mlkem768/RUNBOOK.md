# Runbook 1: nginx s hybridní skupinou X25519MLKEM768

> Jazyk: **CZ** · English: [RUNBOOK.en.md](RUNBOOK.en.md)
>
> Operační postup krok za krokem. Technická specifikace, úplný kontext a právní upozornění jsou v [README.md](README.md); tento runbook je neopakuje a platí pro něj stejné upozornění. Ověřené verze a datum: OpenSSL 3.5.10, nginx 1.30.9, Debian 13 (x86_64), naposledy ověřeno 14. 12. 2026 – viz [VERIFIED.md](VERIFIED.md) a [lab/](lab/).
> Licence: texty [CC BY 4.0](../../LICENSE), příkazy a ukázky konfigurací [MIT](../../LICENSE-CODE).

## 1. Předpoklady (Pre-checks)

```bash
/opt/nginx-1.30.9/sbin/nginx -V 2>&1 | head -4
```

Očekáváno (lab): `nginx version: nginx/1.30.9` a `built with OpenSSL 3.5.10 1 Dec 2026`. Pokud nginx ještě není sestaven, postupujte podle [README.md](README.md), kap. 1, nebo skriptu [lab/build.sh](lab/build.sh). Klient pro ověření potřebuje OpenSSL ≥ 3.5 (`openssl version`).

## 2. Záloha (Backup)

Před změnou zálohujte stávající konfiguraci (cesta `--conf-path` z [README.md](README.md), kap. 1):

```bash
cp -a /etc/nginx/nginx.conf /etc/nginx/nginx.conf.bak-YYYYMMDD
```

Příkaz zálohy nebyl součástí labu (NEOVĚŘENO). Starý nginx nechte na místě v jeho prefixu pro případný návrat.

## 3. Aplikace změny (Apply)

1. V bloku `server` nastavte (úplný soubor: [lab/nginx.conf.example](lab/nginx.conf.example); bloky na portech 8443 a 9443–9446 a řádek `user root;` jsou jen pro lab):
   ```nginx
   ssl_protocols TLSv1.2 TLSv1.3;
   ssl_ecdh_curve X25519MLKEM768:X25519:prime256v1;
   ```
2. Test konfigurace a načtení:
   ```bash
   /opt/nginx-1.30.9/sbin/nginx -t
   /opt/nginx-1.30.9/sbin/nginx -s reload
   ```
   Reload za provozu nebyl v labu testován (NEOVĚŘENO).

## 4. Ověření + očekávaný výstup (Verify)

```bash
openssl s_client -connect example.com:443 -servername example.com -tls1_3 -groups X25519MLKEM768 </dev/null
```

Očekáváno (lab): `Negotiated TLS1.3 group: X25519MLKEM768`, `Protocol: TLSv1.3`, `Peer signature type: ecdsa_secp256r1_sha256`.

```bash
openssl s_client -connect example.com:443 -servername example.com -tls1_3 -groups X25519 </dev/null
```

Očekáváno (lab): `Peer Temp Key: X25519, 253 bits` – klient bez hybridu se stále připojí.

```bash
openssl s_client -connect example.com:443 -servername example.com -tls1_3 -showcerts </dev/null > showcerts.txt
```

Očekáváno: `Verify return code: 0 (ok)` a úplný řetězec (viz [README.md](README.md), kap. 4). Úplný laboratorní běh: [lab/test.sh](lab/test.sh), výstup [lab/logs/](lab/logs/).

## 5. Rollback

1. Obnovte zálohu: `cp -a /etc/nginx/nginx.conf.bak-YYYYMMDD /etc/nginx/nginx.conf` (NEOVĚŘENO), nebo nastavte jen klasické skupiny `ssl_ecdh_curve X25519:prime256v1;` – řádek `ssl_ecdh_curve` neodstraňujte (bez něj platí výchozí seznam OpenSSL 3.5, který hybrid obsahuje).
2. `/opt/nginx-1.30.9/sbin/nginx -t` a `/opt/nginx-1.30.9/sbin/nginx -s reload` (reload NEOVĚŘENO).
3. Ověřte návrat:
   ```bash
   openssl s_client -connect example.com:443 -servername example.com -tls1_3 -groups X25519MLKEM768:X25519 </dev/null
   ```
   Očekáváno (lab, test 11): `Peer Temp Key: X25519, 253 bits`.
4. Při potížích spusťte původní nginx z jeho prefixu.

## 6. Šablona záznamu do change logu (Change log template)

| Datum | Host | Verze | Výsledek ověření | Kdo provedl |
|---|---|---|---|---|
| YYYY-MM-DD HH:MM | `example.com` | OpenSSL 3.5.10, nginx 1.30.9 | … | … |
