# Návod 1: nginx s hybridní skupinou X25519MLKEM768

> **Naposledy ověřeno: 14. 12. 2026** · OpenSSL **3.5.10** · nginx **1.30.9** (stable) · Debian 13 (trixie), x86_64 · podrobnosti: [VERIFIED.md](VERIFIED.md)
> English version: [README.en.md](README.en.md)

## Co návod řeší a co ne

**Řeší:** nastavení nginx tak, aby v TLS 1.3 nabízel hybridní skupinu pro výměnu klíčů **X25519MLKEM768** (X25519 + ML-KEM-768, RFC 10024, Proposed Standard, srpen 2026), a ověření výsledku pomocí `openssl s_client`, včetně kontroly řetězce certifikátů.

**Neřeší – důležité omezení:**

- Hybridní skupina chrání **pouze výměnu klíčů**. **Certifikát serveru a jeho podpis zůstávají klasické** (v labu ECDSA P-256). Ověření identity serveru tím tedy post-kvantové není.
- TLS 1.2 hybridní skupinu nedostane. Dostane ji jen TLS 1.3.
- Hybrid se použije jen tehdy, když ho umí i klient. Jinak se dohodne klasická skupina (X25519, P-256).
- Návod není audit ani záruka. Je to popis postupu, který prošel popsaným labem v uvedených verzích. Na jiném systému nebo s jinými verzemi může být výsledek jiný.

## Předpoklady

- **OpenSSL ≥ 3.5.** ML-KEM je v něm přímo, nepotřebujete žádného dalšího poskytovatele. V labu je testováno jen 3.5.10.
- **nginx musí být sestavený proti tomuto OpenSSL.** Zkontrolujte `nginx -V`: řádek `built with OpenSSL` musí uvádět verzi 3.5 nebo vyšší. U balíčku z distribuce to záleží na distribuci a tento návod to nepokrývá (NEOVĚŘENO).
- Použijte aktuální stable nginx. V den ověření to byla 1.30.9; vydání z 9. 12. 2026 obsahuje opravy chyb, viz [CHANGES-1.30](https://nginx.org/en/CHANGES-1.30). Starší vydání, např. 1.30.7, nepoužívejte.
- Root v čistém Debianu 13 (kontejner nebo VM) s přístupem na internet, asi 10 minut práce.

## 1. Sestavení OpenSSL a nginx

Celý postup je ve skriptu [lab/build.sh](lab/build.sh). Podstatné kroky (příkazy jsou stejné jako ve skriptu):

```bash
# OpenSSL: stažení a kontrola SHA-256 vydaného vedle archivu
curl -fsSLO https://github.com/openssl/openssl/releases/download/openssl-3.5.10/openssl-3.5.10.tar.gz
curl -fsSLO https://github.com/openssl/openssl/releases/download/openssl-3.5.10/openssl-3.5.10.tar.gz.sha256
echo "$(cut -d' ' -f1 openssl-3.5.10.tar.gz.sha256)  openssl-3.5.10.tar.gz" | sha256sum -c -

# nginx: stažení a kontrola PGP podpisu (klíče z https://nginx.org/en/pgp_keys.html)
curl -fsSLO https://nginx.org/download/nginx-1.30.9.tar.gz
curl -fsSLO https://nginx.org/download/nginx-1.30.9.tar.gz.asc
gpg --verify nginx-1.30.9.tar.gz.asc nginx-1.30.9.tar.gz

# OpenSSL do vlastního prefixu
tar xzf openssl-3.5.10.tar.gz && cd openssl-3.5.10
./Configure --prefix=/opt/openssl-3.5.10 --libdir=lib no-docs
make -j"$(nproc)" && make install_sw install_ssldirs && cd ..

# nginx proti tomuto OpenSSL
tar xzf nginx-1.30.9.tar.gz && cd nginx-1.30.9
./configure --prefix=/opt/nginx-1.30.9 --sbin-path=/opt/nginx-1.30.9/sbin/nginx \
  --conf-path=/etc/nginx/nginx.conf --pid-path=/run/nginx.pid \
  --error-log-path=/var/log/nginx/error.log --http-log-path=/var/log/nginx/access.log \
  --with-http_ssl_module --with-http_v2_module \
  --with-cc-opt="-I/opt/openssl-3.5.10/include" \
  --with-ld-opt="-L/opt/openssl-3.5.10/lib -Wl,-rpath,/opt/openssl-3.5.10/lib"
make -j"$(nproc)" && make install
```

Kontrola:

```text
$ /opt/nginx-1.30.9/sbin/nginx -V 2>&1 | head -4
nginx version: nginx/1.30.9
built by gcc 14.2.0 (Debian 14.2.0-19)
built with OpenSSL 3.5.10 1 Dec 2026
TLS SNI support enabled
```

V labu se podpis nginx kontroloval proti klíčům stáhnutým z nginx.org při prvním použití (gpg je proto označil jako nedůvěryhodné). Otisk podepisujícího klíče proto porovnejte s údaji na [nginx.org/en/pgp_keys.html](https://nginx.org/en/pgp_keys.html) (otisk z labu je ve [VERIFIED.md](VERIFIED.md)).

Starý nginx nechte na místě (jiný prefix), pro případný návrat.

## 2. Konfigurace

Celý ověřený soubor: [lab/nginx.conf.example](lab/nginx.conf.example). Podstatná část serveru:

```nginx
server {
    listen 443 ssl;
    listen [::]:443 ssl;
    http2 on;
    server_name example.com;

    ssl_certificate     /etc/nginx/tls/fullchain.pem;   # server + intermediate
    ssl_certificate_key /etc/nginx/tls/privkey.pem;

    ssl_protocols TLSv1.2 TLSv1.3;

    # hybrid na prvním místě, X25519 a P-256 jako záloha pro klienty bez hybridu
    ssl_ecdh_curve X25519MLKEM768:X25519:prime256v1;
}
```

Poznámky:

- `ssl_ecdh_curve` je seznam oddělený dvojtečkou, pořadí je pořadí preference serveru.
- V labu nginx **bez** této direktivy také dohodl X25519MLKEM768 (výchozí seznam OpenSSL 3.5). Direktiva dělá volbu explicitní, takže nezávisí na výchozích hodnotách knihovny.
- Chcete-li poslouchat na konkrétních adresách, použijte ukázkové adresy ze vyhrazených rozsahů, např. `listen 192.0.2.10:443 ssl;` a `listen [2001:db8::10]:443 ssl;`. V labu se poslouchalo na všech adresách, konkrétní adresy zde nebyly zkoušeny (NEOVĚŘENO).
- Klientská část hybridního klíče je větší než u samotného X25519 (podle RFC 10024 1184 B ML-KEM-768 + 32 B X25519, v labu neměřeno). Některé síťové prvky s velkým ClientHello mívají potíže. Pokud zákazníci hlásí zpožděné nebo neúspěšné spojení, zkuste test z kroku 3 z jejich sítě (NEOVĚŘENO, v labu nezkoušeno).

Kontrola a načtení:

```bash
/opt/nginx-1.30.9/sbin/nginx -t
/opt/nginx-1.30.9/sbin/nginx -s reload     # reload v labu netestován; v labu byl nginx spuštěn od začátku s touto konfigurací
```

## 3. Ověření, že se dohodl hybrid

Potřebujete klienta s OpenSSL ≥ 3.5. Ukázky níže jsou z labu (server `example.com`, certifikát od laboratorní CA).

**a) Hybrid vyžádaný klientem**

```bash
openssl s_client -connect example.com:443 -servername example.com -tls1_3 -groups X25519MLKEM768 </dev/null
```

Hledejte řádky:

```text
Negotiated TLS1.3 group: X25519MLKEM768
Protocol: TLSv1.3
Peer signature type: ecdsa_secp256r1_sha256
```

Řádek **`Negotiated TLS1.3 group`** říká, jaká skupina se dohodla. Řádek `Peer signature type` ukazuje, že podpis serveru je klasický (ECDSA). To je očekávané: hybrid se týká jen výměny klíčů.

**b) Záloha pro klienta bez hybridu (negativní test)**

```bash
openssl s_client -connect example.com:443 -servername example.com -tls1_3 -groups X25519 </dev/null
```

V labu bylo ve výstupu `Peer Temp Key: X25519, 253 bits` a řádek `Negotiated TLS1.3 group` chyběl. Klasické skupiny tedy poznáte podle `Peer Temp Key`, hybridní podle `Negotiated TLS1.3 group`.

**c) Klient bez parametru `-groups`**

```bash
openssl s_client -connect example.com:443 -servername example.com -tls1_3 </dev/null
```

OpenSSL 3.5 jako klient nabídl hybrid sám a výsledek byl `X25519MLKEM768`.

**d) TLS 1.2**

```bash
openssl s_client -connect example.com:443 -servername example.com -tls1_2 </dev/null
```

V labu: `Protocol: TLSv1.2`, šifra `ECDHE-ECDSA-AES256-GCM-SHA384`, žádná zmínka o ML-KEM. Hybrid je jen v TLS 1.3.

**e) Klient nabízí jen skupinu, kterou server ve svém seznamu nemá**

```bash
openssl s_client -connect example.com:443 -servername example.com -tls1_3 -groups secp384r1 </dev/null
```

V labu skončilo spojení chybou `ssl/tls alert handshake failure`. Server s `ssl_ecdh_curve X25519MLKEM768:X25519:prime256v1` tedy odmítne klienta, který umí jen skupiny mimo tento seznam. Zvažte to při zužování seznamu.

**f) curl**

```bash
curl -sv --curves X25519MLKEM768 https://example.com/ -o /dev/null
```

V labu (curl 8.14.1 s OpenSSL 3.5.10): `SSL connection using TLSv1.3 / TLS_AES_256_GCM_SHA384 / X25519MLKEM768 / id-ecPublicKey`. Zda curl hybrid umí, záleží na TLS knihovně, se kterou je sestavený.

Úplný průběh testu: [lab/test.sh](lab/test.sh), výstup: [lab/logs/](lab/logs/).

## 4. Kontrola řetězce certifikátů: `openssl s_client -showcerts`

Hybridní skupina na řetězec nemá vliv. Chyba v řetězci (chybějící intermediate, špatné pořadí, prošlý certifikát) se projeví u klientů bez ohledu na výměnu klíčů, proto ho zkontrolujte zvlášť.

```bash
openssl s_client -connect example.com:443 -servername example.com -tls1_3 -showcerts </dev/null > showcerts.txt
```

Ve výstupu je sekce `Certificate chain`. Příklad z labu (laboratorní CA, ne skutečný řetězec):

```text
Certificate chain
 0 s:CN=example.com
   i:O=Example Lab, CN=Example Lab Issuing CA
   a:PKEY: EC, (prime256v1); sigalg: ecdsa-with-SHA256
   v:NotBefore: Dec 14 15:21:31 2026 GMT; NotAfter: Jan 13 15:21:31 2027 GMT
 1 s:O=Example Lab, CN=Example Lab Issuing CA
   i:O=Example Lab, CN=Example Lab Root CA
   a:PKEY: EC, (prime256v1); sigalg: ecdsa-with-SHA256
   v:NotBefore: Dec 14 15:21:31 2026 GMT; NotAfter: Jan 13 15:21:31 2027 GMT
```

Jak číst:

- `s:` je subjekt, `i:` vydavatel. Vydavatel certifikátu 0 musí být subjekt certifikátu 1, a tak dál.
- Server by měl poslat **server certifikát + intermediate certifikáty**. Kořenovou CA posílat nemusí a obvykle neposílá. Tady proto vidíte 2 certifikáty.
- `sigalg` a `PKEY` ukazují algoritmy v certifikátech. V ukázce jsou klasické (ECDSA P-256). Hybrid v TLS na tom nic nemění.
- `v:` je platnost. Prošlý certifikát v řetězci rozbije spojení.
- Na konci výstupu hledejte `Verification: OK` / `Verify return code: 0 (ok)`. Kořen se hledá v úložišti důvěryhodných CA klienta; v labu byl zadán přes `-CAfile root.pem`.

Rozdělení řetězce na soubory a kontrola každého certifikátu:

```bash
awk '/BEGIN CERTIFICATE/{n++; on=1} on{print > ("c" n ".pem")} /END CERTIFICATE/{on=0; close("c" n ".pem")}' showcerts.txt
for f in c1.pem c2.pem; do
  openssl x509 -in $f -noout -subject -issuer -dates -ext basicConstraints
done
openssl verify -CAfile root.pem -untrusted c2.pem -show_chain -verify_hostname example.com c1.pem
```

V labu:

```text
c1.pem: OK
Chain:
depth=0: CN=example.com (untrusted)
depth=1: O=Example Lab, CN=Example Lab Issuing CA (untrusted)
depth=2: O=Example Lab, CN=Example Lab Root CA
```

Typická chyba, když server intermediate neposílá (v labu ověřeno ověřením samotného server certifikátu bez intermediate):

```text
error 20 at 0 depth lookup: unable to get local issuer certificate
```

Náprava: v `ssl_certificate` použijte soubor, který obsahuje server certifikát a hned za ním intermediate certifikáty (v labu `fullchain.pem`).

Poznámka k ukázkám: výstup `-showcerts` skutečného serveru obsahuje jména a sériová čísla. Než ho někam vložíte, projděte ho a nahraďte vlastní údaje placeholdery.

## 5. Návrat zpět

1. Odeberte nebo upravte řádek `ssl_ecdh_curve` (např. `ssl_ecdh_curve X25519:prime256v1;`).
2. `nginx -t` a načtěte konfiguraci (`nginx -s reload`).
3. Zopakujte krok 3: hybrid se už nemá dohodnout.
4. Při potížích spusťte původní nginx z jeho prefixu.

Kroky 2–4 jsou obecný postup; v labu byl otestován jen stav bez direktivy (viz poznámka v kroku 2).

## Co v labu nebylo zkoušeno (NEOVĚŘENO)

- Docker/Podman: lab běžel v čistém rootfs Debianu 13 spuštěném přes bubblewrap (viz [VERIFIED.md](VERIFIED.md)).
- Balíčky nginx z distribucí, jiné OS a architektury než x86_64.
- Prohlížeče a klienti mimo OpenSSL 3.5.10 a curl 8.14.1.
- Síťové prvky mezi klientem a serverem, HelloRetryRequest, reload za provozu, konkrétní IP v `listen`.

## Licence

Text je pod CC BY 4.0 ([LICENSE](../../LICENSE)), skripty a ukázkové konfigurace pod MIT ([LICENSE-CODE](../../LICENSE-CODE)).
