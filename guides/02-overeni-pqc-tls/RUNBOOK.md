# Runbook 2: ověření hybridní dohody klíče X25519MLKEM768 a řetězce certifikátů

> Jazyk: **CZ** · English: [RUNBOOK.en.md](RUNBOOK.en.md)
>
> Operační postup krok za krokem. Technická specifikace, úplný kontext a právní upozornění jsou v [README.md](README.md); tento runbook je neopakuje a platí pro něj stejné upozornění. Ověřené verze a datum: OpenSSL 3.5.10, Debian 13 (x86_64), naposledy ověřeno 19. 12. 2026 – viz [VERIFIED.md](VERIFIED.md) a [lab/](lab/). Příkazy spouštějte jen proti serverům, které sami provozujete nebo k tomu máte svolení.
> Licence: texty [CC BY 4.0](../../LICENSE), příkazy a ukázky konfigurací [MIT](../../LICENSE-CODE).

## 1. Předpoklady (Pre-checks)

```bash
openssl version
```

Očekáváno: OpenSSL ≥ 3.5 (lab: `OpenSSL 3.5.10 1 Dec 2026 (Library: OpenSSL 3.5.10 1 Dec 2026)`). Cílový server zde jako `example.com` (IPv4 `192.0.2.10`, IPv6 `2001:db8::10`).

## 2. Záloha (Backup)

Není potřeba: postup je čistě read-only kontrola z klienta a nemění konfiguraci serveru.

## 3. Provedení (Execute)

Laboratorní test (jen lokálně, `127.0.0.1`, bez externí sítě):

```bash
bash lab/test.sh            # nebo OPENSSL=/opt/openssl-3.5.10/bin/openssl bash lab/test.sh
```

Kontrola vlastního serveru:

```bash
openssl s_client -connect example.com:443 -servername example.com -verify_hostname example.com \
  -tls1_3 -groups X25519MLKEM768 </dev/null 2>&1 \
  | grep -E "Protocol|Negotiated TLS1.3 group|Peer Temp Key|Server Temp Key|Peer signature type|Verify return code"

openssl s_client -connect example.com:443 -servername example.com \
  -tls1_3 -groups X25519 </dev/null 2>&1 | grep -E "Negotiated TLS1.3 group|Peer Temp Key"
```

Řetězec certifikátů: příkazy z [README.md](README.md), kap. 3 (`-showcerts`, `openssl x509`, `openssl verify`).

## 4. Ověření + očekávaný výstup (Verify)

- [lab/test.sh](lab/test.sh): lab 12 PASS, 0 FAIL, návratový kód 0 ([VERIFIED.md](VERIFIED.md)).
- Hybrid: `Negotiated TLS1.3 group: X25519MLKEM768`, `Protocol: TLSv1.3`, `Verify return code: 0 (ok)`.
- Klasická skupina: `X25519` a žádné `MLKEM`.
- Řetězec: `openssl verify -show_chain -CAfile root.pem -untrusted cert-2.pem cert-1.pem` končí `OK`.

## 5. Rollback

N/A – postup je pouze read-only kontrola a nic na serveru nemění.

## 6. Šablona záznamu do change logu (Change log template)

| Datum | Host | Verze | Výsledek ověření | Kdo provedl |
|---|---|---|---|---|
| YYYY-MM-DD HH:MM | `example.com` | OpenSSL 3.5.10 (klient) | … | … |
