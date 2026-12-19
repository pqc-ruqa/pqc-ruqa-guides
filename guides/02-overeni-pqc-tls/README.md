# Návod 2: ověření hybridní dohody klíče X25519MLKEM768 a řetězce certifikátů

> **Naposledy ověřeno: 19. 12. 2026** · OpenSSL **3.5.10** · podrobnosti: [VERIFIED.md](VERIFIED.md)
> English version: [README.en.md](README.en.md)
> Operační runbook: [RUNBOOK.md](RUNBOOK.md)
>
> **Upozornění.** Tento návod je orientační technický popis postupu, který jsme 19. 12. 2026 vyzkoušeli v laboratoři s OpenSSL 3.5.10. Není to audit ani odborné poradenství. Texty, skripty a příklady se poskytují bez záruky jakéhokoli druhu a jejich použití je na vaše vlastní riziko. Příkazy spouštějte jen proti serverům, které sami provozujete nebo k tomu máte svolení. Na jiných verzích nebo systémech může být výsledek jiný. Tím není dotčena odpovědnost, kterou podle zákona nelze vyloučit.

## Co návod řeší a co ne

**Řeší:** jak z příkazové řádky pomocí `openssl s_client` zjistit, (1) jakou skupinu pro dohodu klíče server v TLS 1.3 dohodl, zda hybridní **X25519MLKEM768**, nebo klasickou, a (2) jaké algoritmy klíčů a podpisů mají jednotlivé certifikáty v řetězci (leaf → intermediate CA → root CA).

**Neřeší:** nastavení serveru (to je v [návodu 1](../01-nginx-x25519mlkem768/README.md)), jiné protokoly než TLS 1.3 přes TCP ani posouzení celé konfigurace serveru.

## Dva oddělené signály

| Signál | Co říká | Kde ho vidíte |
|---|---|---|
| Skupina dohody klíče | jak se ustavil sdílený klíč relace; hybrid X25519MLKEM768 kombinuje X25519 a ML-KEM-768 | `Negotiated TLS1.3 group`, `Peer Temp Key` / `Server Temp Key` |
| Certifikáty a podpisy v řetězci | jak server a certifikační autority prokazují identitu; dnes typicky ECDSA P-256 nebo RSA | `Peer signature type`, výpis `openssl x509 -text` každého certifikátu |

Hybridní dohoda klíče se týká jen prvního řádku. Certifikát serveru i certifikáty CA mohou zůstat klasické (např. ECDSA P-256 nebo RSA 2048/3072/4096) a ověření identity serveru pak postkvantové není. Proto je dobré oba signály číst odděleně: „hybrid dohodnut“ neznamená „postkvantový řetězec“.

## Předpoklady

- **OpenSSL ≥ 3.5** na straně klienta (ML-KEM je přímo v něm). Zkontrolujte `openssl version`. V labu je testováno jen 3.5.10.
- Server, který sami provozujete, zde jako `example.com` (IPv4 `192.0.2.10`, IPv6 `2001:db8::10`).

## 1. Hybridní skupina

```bash
openssl s_client -connect example.com:443 -servername example.com -verify_hostname example.com \
  -tls1_3 -groups X25519MLKEM768 </dev/null 2>&1 \
  | grep -E "Protocol|Negotiated TLS1.3 group|Peer Temp Key|Server Temp Key|Peer signature type|Verify return code"
```

Očekávaný výsledek, pokud server hybrid nabízí:

```text
Negotiated TLS1.3 group: X25519MLKEM768
Protocol: TLSv1.3
Verify return code: 0 (ok)
```

Pokud server hybrid nenabízí a klient nabídne jen `X25519MLKEM768`, spojení skončí chybou `handshake failure`. Řádek `Server Temp Key` / `Peer Temp Key` u hybridní skupiny OpenSSL 3.5 nemusí vypsat; rozhodující je `Negotiated TLS1.3 group`.

Konkrétní adresu lze zadat i přímo: `-connect 192.0.2.10:443` nebo `-connect '[2001:db8::10]:443'` (vždy s `-servername example.com`).

## 2. Kontrola návratu na klasickou skupinu

```bash
openssl s_client -connect example.com:443 -servername example.com \
  -tls1_3 -groups X25519 </dev/null 2>&1 | grep -E "Negotiated TLS1.3 group|Peer Temp Key"
```

Očekáváno: `X25519` a žádné `MLKEM`. Tím ověříte, že klient bez hybridní skupiny se se serverem stále domluví.

## 3. Řetězec certifikátů a klíče CA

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

`cert-1.pem` je certifikát serveru (leaf), další jsou intermediate CA. Root CA server obvykle neposílá; najdete ho v úložišti důvěryhodných CA klienta (řádek `issuer` posledního certifikátu).

Jak číst výpis:

| Výpis | Význam |
|---|---|
| `Public Key Algorithm: id-ecPublicKey` + `ASN1 OID: prime256v1` / `NIST CURVE: P-256` | klíč ECDSA P-256 |
| `ASN1 OID: secp384r1` / `NIST CURVE: P-384` | klíč ECDSA P-384 |
| `Public Key Algorithm: rsaEncryption` + `Public-Key: (2048 bit)` / `(3072 bit)` / `(4096 bit)` | klíč RSA dané velikosti |
| `Signature Algorithm: ecdsa-with-SHA256` | certifikát podepsal vydavatel klíčem ECDSA |
| `Signature Algorithm: sha256WithRSAEncryption` | certifikát podepsal vydavatel klíčem RSA |

Pozor: `Signature Algorithm` u certifikátu popisuje klíč **vydavatele** (o úroveň výš), `Public Key Algorithm` klíč **samotného certifikátu**. Intermediate CA s klíčem ECDSA P-256 tak může být podepsaná root CA s klíčem RSA.

Úplnost řetězce ověříte příkazem (root CA uložte jako `root.pem`):

```bash
openssl verify -show_chain -CAfile root.pem -untrusted cert-2.pem cert-1.pem
```

## 4. Prohlížeče

Chrome a Edge v aktuálních verzích nabízejí X25519MLKEM768 ve výchozím nastavení; jde o zásadu (politiku) výrobce prohlížeče, ne o normu, a může se měnit. Chování konkrétní verze prohlížeče jsme v labu nezkoušeli (NEOVĚŘENO).

## 5. Laboratorní test

[lab/test.sh](lab/test.sh) běží jen lokálně (`127.0.0.1`, náhodný port, bez externí sítě): vytvoří dočasný řetězec root CA RSA 3072 → intermediate CA ECDSA P-256 → leaf ECDSA P-256 pro `example.com`, spustí `openssl s_server` se skupinami `X25519MLKEM768:X25519` a ověří body 1–3. Dočasné soubory se po doběhu smažou.

```bash
bash lab/test.sh            # nebo OPENSSL=/opt/openssl-3.5.10/bin/openssl bash lab/test.sh
```

## Související

- [Návod 1: nginx s hybridní skupinou X25519MLKEM768](../01-nginx-x25519mlkem768/README.md)
