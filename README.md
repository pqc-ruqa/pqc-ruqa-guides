# pqc-ruqa-guides

**Česky** · [English below](#english)

Veřejné návody k nasazení post-kvantového TLS (hybridní výměna klíčů ML-KEM, skupina X25519MLKEM768) s OpenSSL a nginx. Každý návod uvádí přesné verze, datum posledního ověření a to, co se ověřovat nepodařilo.

## Návody

| Návod | Naposledy ověřeno | Verze |
|---|---|---|
| [01 – nginx s X25519MLKEM768 (CZ)](guides/01-nginx-x25519mlkem768/README.md) · [EN](guides/01-nginx-x25519mlkem768/README.en.md) | 14. 12. 2026 | OpenSSL 3.5.10, nginx 1.30.9 |

## Co repozitář je a není

- Je to sbírka postupů, které prošly popsaným laboratorním testem. Skripty a logy jsou v adresáři `lab/` u každého návodu.
- Hybridní skupina chrání výměnu klíčů. Certifikát serveru a podpisy zůstávají klasické. Každý návod to říká výslovně.
- Není to audit, hodnocení ani záruka. Texty a příklady se poskytují bez záruky; na jiném systému nebo s jinými verzemi může být výsledek jiný.
- Příklady používají jen vyhrazené hodnoty: `example.com`, `192.0.2.0/24`, `2001:db8::/32`. Žádné klíče ani skutečné certifikáty.

## Opravy a příspěvky

Chybu v návodu nahlaste jako issue (bez citlivých údajů) nebo viz [SECURITY.md](SECURITY.md). Každá změna jde přes pull request a potřebuje review vlastníků podle [CODEOWNERS](.github/CODEOWNERS).

## Licence

Texty: [CC BY 4.0](LICENSE). Skripty a ukázkové konfigurace: [MIT](LICENSE-CODE).

Související web: https://pqc.metelescu.cz

---

## English

Public guides for deploying post-quantum TLS (hybrid ML-KEM key exchange, group X25519MLKEM768) with OpenSSL and nginx. Each guide lists exact versions, the date of the last verification and what could not be verified.

### Guides

| Guide | Last verified | Versions |
|---|---|---|
| [01 – nginx with X25519MLKEM768 (EN)](guides/01-nginx-x25519mlkem768/README.en.md) · [CZ](guides/01-nginx-x25519mlkem768/README.md) | 14 Dec 2026 | OpenSSL 3.5.10, nginx 1.30.9 |

### What this repository is and is not

- A collection of procedures that passed the lab test described in each guide. Scripts and logs are in each guide's `lab/` directory.
- The hybrid group protects the key exchange only. The server certificate and signatures stay classical. Every guide says so explicitly.
- Not an audit, an assessment or a guarantee. Texts and examples are provided without warranty; results can differ on other systems or versions.
- Examples use reserved values only: `example.com`, `192.0.2.0/24`, `2001:db8::/32`. No keys and no real certificates.

### Corrections and contributions

Report an error in a guide as an issue (without sensitive data) or see [SECURITY.md](SECURITY.md). Every change goes through a pull request and needs a review from the owners listed in [CODEOWNERS](.github/CODEOWNERS).

### Licence

Texts: [CC BY 4.0](LICENSE). Scripts and example configuration: [MIT](LICENSE-CODE).

Related website: https://pqc.metelescu.cz
