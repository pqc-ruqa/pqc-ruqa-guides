# Návod 1: nginx s hybridní skupinou X25519MLKEM768

> **Naposledy ověřeno: 14. 12. 2026** · OpenSSL **3.5.10** · nginx **1.30.9** (stabilní) · Debian 13 (trixie), x86_64 · podrobnosti: [VERIFIED.md](VERIFIED.md)
> English version: [README.en.md](README.en.md)
> Operační runbook: [RUNBOOK.md](RUNBOOK.md)
>
> **Upozornění.** Tento návod je orientační technický popis postupu, který jsme 14. 12. 2026 vyzkoušeli v laboratoři s OpenSSL 3.5.10, nginx 1.30.9 a Debianem 13 (x86_64). Není to audit ani odborné poradenství. Texty, skripty a příklady se poskytují bez záruky jakéhokoli druhu a jejich použití je na vaše vlastní riziko. Před nasazením na ostrý provoz je vyzkoušejte v testovacím prostředí a zálohujte stávající konfiguraci. Na jiných verzích nebo systémech může být výsledek jiný. Tím není dotčena odpovědnost, kterou podle zákona nelze vyloučit.

## Co návod řeší a co ne

**Řeší:** nastavení nginx tak, aby v TLS 1.3 nabízel hybridní skupinu pro výměnu klíčů **X25519MLKEM768** (X25519 + ML-KEM-768, RFC 10024, Proposed Standard, srpen 2026), a ověření výsledku pomocí `openssl s_client`, včetně kontroly řetězce certifikátů.

**Neřeší – důležité omezení:**

- Hybridní skupina chrání **pouze výměnu klíčů**. **Certifikát serveru a jeho podpis zůstávají klasické** (v labu ECDSA P-256). Ověření identity serveru tím tedy postkvantové není.
- TLS 1.2 hybridní skupinu nedostane. Dostane ji jen TLS 1.3.
- Hybrid se použije jen tehdy, když ho umí i klient. Jinak se dohodne klasická skupina (X25519, P-256).
- Návod je orientační a není audit ani záruka. Použití je na vaše vlastní riziko; před nasazením na ostrý provoz ho vyzkoušejte mimo ostrý provoz (viz upozornění nahoře). Na jiném systému nebo s jinými verzemi může být výsledek jiný.

## Předpoklady

- **OpenSSL ≥ 3.5.** ML-KEM je v něm přímo, nepotřebujete žádného dalšího poskytovatele. V labu je testováno jen 3.5.10.
- **nginx musí být sestavený s tímto OpenSSL.** Zkontrolujte `nginx -V`: řádek `built with OpenSSL` musí uvádět verzi 3.5 nebo vyšší. U balíčku z distribuce to záleží na distribuci a tento návod to nepokrývá (NEOVĚŘENO).
- Použijte aktuální stabilní (stable) nginx. V den ověření to byla 1.30.9; vydání z 9. 12. 2026 obsahuje opravy, které vydavatel označil jako Security, viz [CHANGES-1.30](https://nginx.org/en/CHANGES-1.30). Starší vydání, např. 1.30.7, nepoužívejte. Před nasazením ověřte, zda už nevyšla novější verze.
- Účet root v čistém Debianu 13 (kontejner nebo VM) s přístupem na internet, asi 10 minut práce.

## 1. Sestavení OpenSSL a nginx

Celý postup je ve skriptu [lab/build.sh](lab/build.sh). Podstatné kroky (zkrácený výpis; skript navíc používá `--batch` u gpg a `--no-same-owner` u tar):

```bash
# OpenSSL: stažení a kontrola SHA-256 vydaného vedle archivu
curl -fsSLO https://github.com/openssl/openssl/releases/download/openssl-3.5.10/openssl-3.5.10.tar.gz
curl -fsSLO https://github.com/openssl/openssl/releases/download/openssl-3.5.10/openssl-3.5.10.tar.gz.sha256
echo "$(cut -d' ' -f1 openssl-3.5.10.tar.gz.sha256)  openssl-3.5.10.tar.gz" | sha256sum -c -
# Soubor .sha256 je ze stejného místa jako archiv, takže chrání před poškozením při přenosu, ne před podvrhem.
# Proto navíc kontrola PGP podpisu (.asc) klíčem z https://openssl-library.org/source/pubkeys.asc
curl -fsSLO https://github.com/openssl/openssl/releases/download/openssl-3.5.10/openssl-3.5.10.tar.gz.asc
curl -fsSL -o openssl-pubkeys.asc https://openssl-library.org/source/pubkeys.asc
gpg --import openssl-pubkeys.asc
gpg --verify openssl-3.5.10.tar.gz.asc openssl-3.5.10.tar.gz

# nginx: stažení a kontrola PGP podpisu (klíče z https://nginx.org/en/pgp_keys.html)
curl -fsSLO https://nginx.org/download/nginx-1.30.9.tar.gz
curl -fsSLO https://nginx.org/download/nginx-1.30.9.tar.gz.asc
# klíče uvedené na https://nginx.org/en/pgp_keys.html (např. https://nginx.org/keys/arut.key) naimportujte do gpg
for k in $(curl -fsSL https://nginx.org/en/pgp_keys.html | grep -oE '/keys/[a-z0-9._-]+\.key' | sort -u); do
  curl -fsSL "https://nginx.org$k" | gpg --import
done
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

Podpis nginx se v labu kontroloval klíči staženými ze stránky [https://nginx.org/en/pgp_keys.html](https://nginx.org/en/pgp_keys.html); vydání 1.30.9 podepsal klíč dostupný na [https://nginx.org/keys/arut.key](https://nginx.org/keys/arut.key). Klíč i archiv pocházejí ze stejného serveru, takže jde o důvěru při prvním použití (TOFU): kontrola ukáže, že archiv odpovídá klíči z tohoto serveru, ale neověří, že server sám nebyl podvržen. Stránka nginx.org/en/pgp_keys.html otisky neuvádí, jen odkazy na klíče. Otisk klíče z labu je ve [VERIFIED.md](VERIFIED.md): `4338 7825 DDB1 BB97 EC36 BA5D 007C 8D7C 15D8 7369`. Pokud potřebujete vyšší jistotu, získejte otisk jiným způsobem (například od správce distribuce nebo z jiného zdroje) a porovnejte ho s tímto otiskem. Takové porovnání v labu neproběhlo (NEOVĚŘENO).

U OpenSSL platí totéž: klíč z https://openssl-library.org/source/pubkeys.asc pochází z webu vydavatele, jde tedy také o důvěru při prvním použití. Otisk hlavního klíče OpenSSL z labu: `B146 647E 45A7 B339 47AB 226B 2A2C 87D1 6169 2D40` (shoduje se s otiskem uvedeným na stránce openssl-library.org/source; klíč a podpis jsou ze stejného vydavatele).

Starý nginx nechte na místě (jiný prefix), pro případný návrat.

## 2. Konfigurace

Celý ověřený soubor: [lab/nginx.conf.example](lab/nginx.conf.example). V labu do něj `test.sh` před spuštěním vložil řádek `user root;` kvůli sandboxu; v ostrém provozu tento řádek nepoužívejte. Bloky serverů na portech 8443 a 9443–9446 jsou jen pro lab a do produkční konfigurace nepatří. Podstatná část serveru:

```nginx
server {
    listen 443 ssl;
    listen [::]:443 ssl;
    http2 on;
    server_name example.com;

    ssl_certificate     /etc/nginx/tls/fullchain.pem;   # server + intermediate
    ssl_certificate_key /etc/nginx/tls/privkey.pem;   # chmod 600, vlastník root

    ssl_protocols TLSv1.2 TLSv1.3;

    # hybrid na prvním místě, X25519 a P-256 jako záloha pro klienty bez hybridu
    ssl_ecdh_curve X25519MLKEM768:X25519:prime256v1;
}
```

Poznámky:

- `ssl_ecdh_curve` je seznam oddělený dvojtečkou. Seznam určuje, které skupiny server přijme. V labu jsme zkoušeli původní i obrácené pořadí seznamu, s `ssl_prefer_server_ciphers on` i bez něj, a klienta OpenSSL s různým pořadím `-groups`: dohodla se vždy skupina, kterou klient uvedl jako první a kterou server ve svém seznamu měl. Pořadí v `ssl_ecdh_curve` ani `ssl_prefer_server_ciphers` výsledek v těchto kombinacích nezměnily (viz test 10 v [lab/logs/](lab/logs/)). Jiné klienty než OpenSSL 3.5.10 jsme nezkoušeli (NEOVĚŘENO).
- Podle dokumentace nginx ([ssl_ecdh_curve](https://nginx.org/en/docs/http/ngx_http_ssl_module.html#ssl_ecdh_curve)) je u certifikátů ECDSA potřeba mít v seznamu křivku použitou v certifikátu. V labu měl certifikát křivku P-256, která v seznamu je. Certifikáty s jinou křivkou jsme nezkoušeli (NEOVĚŘENO).
- nginx umí seznam skupin nastavit i direktivou `ssl_conf_command Groups`; tento návod používá `ssl_ecdh_curve`.
- Soubor s privátním klíčem chraňte: `chmod 600 /etc/nginx/tls/privkey.pem`, vlastník root. V labu měl klíč práva `-rw-------` a vlastníka root (test 13).
- V labu nginx **bez** této direktivy také dohodl X25519MLKEM768 (výchozí seznam OpenSSL 3.5). Direktiva dělá volbu explicitní, takže nezávisí na výchozích hodnotách knihovny.
- Chcete-li poslouchat na konkrétních adresách, použijte ukázkové adresy ze vyhrazených rozsahů, např. `listen 192.0.2.10:443 ssl;` a `listen [2001:db8::10]:443 ssl;`. V labu se poslouchalo na všech adresách, konkrétní adresy zde nebyly zkoušeny (NEOVĚŘENO).
- Klientský podíl výměny klíčů (key share) u hybridu je větší než u samotného X25519 (podle RFC 10024 1184 B ML-KEM-768 + 32 B X25519, v labu neměřeno). Některé síťové prvky s velkým ClientHello mívají potíže. Pokud zákazníci hlásí zpožděné nebo neúspěšné spojení, zkuste test z kroku 3 z jejich sítě (NEOVĚŘENO, v labu nezkoušeno).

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

Úplný průběh testu: [lab/test.sh](lab/test.sh), výstup: [lab/logs/](lab/logs/). Logy jsou surový výstup cizích nástrojů (gpg, curl, openssl); hlášky v nich pocházejí od těchto nástrojů, nejsou naším tvrzením.

## 4. Kontrola řetězce certifikátů: `openssl s_client -showcerts`

Hybridní skupina na řetězec nemá vliv. Chyba v řetězci (chybějící zprostředkující certifikát, špatné pořadí, prošlý certifikát) se projeví u klientů bez ohledu na výměnu klíčů, proto ho zkontrolujte zvlášť.

```bash
openssl s_client -connect example.com:443 -servername example.com -tls1_3 -showcerts </dev/null > showcerts.txt
```

Ve výstupu je sekce `Certificate chain`. Příklad z labu (laboratorní CA, ne skutečný řetězec):

```text
Certificate chain
 0 s:CN=example.com
   i:O=Example Lab, CN=Example Lab Issuing CA
   a:PKEY: EC, (prime256v1); sigalg: ecdsa-with-SHA256
   v:NotBefore: Dec 14 15:34:56 2026 GMT; NotAfter: Jan 13 15:34:56 2027 GMT
 1 s:O=Example Lab, CN=Example Lab Issuing CA
   i:O=Example Lab, CN=Example Lab Root CA
   a:PKEY: EC, (prime256v1); sigalg: ecdsa-with-SHA256
   v:NotBefore: Dec 14 15:34:56 2026 GMT; NotAfter: Jan 13 15:34:56 2027 GMT
```

Jak číst:

- `s:` je subjekt, `i:` vydavatel. Vydavatel certifikátu 0 musí být subjekt certifikátu 1, a tak dál.
- Server by měl poslat **certifikát serveru + zprostředkující (intermediate) certifikáty**. Kořenovou CA posílat nemusí a obvykle neposílá. Tady proto vidíte 2 certifikáty.
- `sigalg` a `PKEY` ukazují algoritmy v certifikátech. V ukázce jsou klasické (ECDSA P-256). Hybrid v TLS na tom nic nemění.
- `v:` je platnost. Prošlý certifikát v řetězci rozbije spojení.
- Na konci výstupu hledejte `Verification: OK` / `Verify return code: 0 (ok)`. Kořen se hledá v úložišti důvěryhodných CA klienta; v labu byl zadán přes `-CAfile root.pem`. `root.pem` je certifikát laboratorní kořenové CA, který při testu vytvořil [lab/gen-certs.sh](lab/gen-certs.sh). Pro skutečný server použijte kořenovou CA, které důvěřujete, nebo `-CAfile` vynechte, pokud je kořen v systémovém úložišti klienta.

Rozdělení řetězce na soubory a kontrola každého certifikátu:

```bash
awk '/BEGIN CERTIFICATE/{n++; on=1} on{print > ("c" n ".pem")} /END CERTIFICATE/{on=0; close("c" n ".pem")}' showcerts.txt
for f in c1.pem c2.pem; do
  openssl x509 -in $f -noout -subject -issuer -dates -ext basicConstraints
done
# root.pem = kořenová CA (v labu laboratorní, z lab/gen-certs.sh)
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

Typická chyba, když server zprostředkující certifikát neposílá (v labu ověřeno ověřením samotného certifikátu serveru bez zprostředkujícího certifikátu):

```text
error 20 at 0 depth lookup: unable to get local issuer certificate
```

Náprava: v `ssl_certificate` použijte soubor, který obsahuje certifikát serveru a hned za ním zprostředkující certifikáty (v labu `fullchain.pem`).

Poznámka k ukázkám: výstup `-showcerts` skutečného serveru obsahuje jména a sériová čísla. Než ho někam vložíte, projděte ho a nahraďte vlastní údaje zástupnými hodnotami.

## 5. Návrat zpět

1. Nastavte výslovně jen klasické skupiny: `ssl_ecdh_curve X25519:prime256v1;`. **Řádek `ssl_ecdh_curve` neodstraňujte**: bez něj platí výchozí seznam OpenSSL 3.5, který hybrid obsahuje. V labu server bez direktivy dohodl `X25519MLKEM768` (test 12).
2. `nginx -t` a načtěte konfiguraci (`nginx -s reload`).
3. Zkontrolujte návrat:
```bash
openssl s_client -connect example.com:443 -servername example.com -tls1_3 -groups X25519MLKEM768:X25519 </dev/null
```
   V labu (server s `ssl_ecdh_curve X25519:prime256v1;`) byl výsledek `Peer Temp Key: X25519, 253 bits` a hybrid se nedohodl, a to i pro klienta bez `-groups` (test 11).
4. Při potížích spusťte původní nginx z jeho prefixu.

V labu byl stav s `ssl_ecdh_curve X25519:prime256v1;` spuštěn jako samostatný server na portu 9443; přechod přes reload za provozu testován nebyl (NEOVĚŘENO).

## Co v labu nebylo zkoušeno (NEOVĚŘENO)

- Docker/Podman: lab běžel v čistém rootfs Debianu 13 spuštěném přes bubblewrap (viz [VERIFIED.md](VERIFIED.md)).
- Balíčky nginx z distribucí, jiné OS a architektury než x86_64.
- Prohlížeče a klienti mimo OpenSSL 3.5.10 a curl 8.14.1.
- Síťové prvky mezi klientem a serverem, HelloRetryRequest, reload za provozu, konkrétní IP v `listen`.

## Licence

Autor / uvedení autorství: RUQA (https://pqc.metelescu.cz). Text návodu je pod CC BY 4.0 ([LICENSE](../../LICENSE)). Úryvky kódu a příkazů v blocích kódu, skripty a ukázkové konfigurace jsou pod MIT ([LICENSE-CODE](../../LICENSE-CODE)).
