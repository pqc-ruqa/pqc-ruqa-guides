# pqc-ruqa-guides

**Česky** · [English below](#english)

Veřejné návody k nastavení hybridní dohody klíče s ML-KEM v TLS 1.3 (X25519MLKEM768, OpenSSL, nginx a HAProxy) a v OpenSSH (mlkem768x25519-sha256). Každý návod uvádí přesné verze, datum posledního ověření a to, co se ověřovat nepodařilo.

> **Upozornění.** Tento repozitář obsahuje orientační technické popisy postupů, které jsme 14. 12., 19. 12. a 22. 12. 2026 vyzkoušeli v laboratoři s OpenSSL 3.5.10, nginx 1.30.9, HAProxy 3.0.11, OpenSSH 10.0p2 a Debianem 13 (x86_64). Není to audit ani odborné poradenství. Texty, skripty a příklady se poskytují bez záruky jakéhokoli druhu a jejich použití je na vaše vlastní riziko. Před nasazením na ostrý provoz je vyzkoušejte v testovacím prostředí a zálohujte stávající konfiguraci. Na jiných verzích nebo systémech může být výsledek jiný. Tím není dotčena odpovědnost, kterou podle zákona nelze vyloučit.

## Návody

| Návod | Naposledy ověřeno | Verze |
|---|---|---|
| [01 – nginx s X25519MLKEM768 (CZ)](guides/01-nginx-x25519mlkem768/README.md) · [EN](guides/01-nginx-x25519mlkem768/README.en.md) · [Runbook CZ](guides/01-nginx-x25519mlkem768/RUNBOOK.md) / [EN](guides/01-nginx-x25519mlkem768/RUNBOOK.en.md) | 14. 12. 2026 | OpenSSL 3.5.10, nginx 1.30.9 |
| [02 – ověření X25519MLKEM768 a řetězce certifikátů (CZ)](guides/02-overeni-pqc-tls/README.md) · [EN](guides/02-overeni-pqc-tls/README.en.md) · [Runbook CZ](guides/02-overeni-pqc-tls/RUNBOOK.md) / [EN](guides/02-overeni-pqc-tls/RUNBOOK.en.md) | 19. 12. 2026 | OpenSSL 3.5.10 |
| [03 – hybridní dohoda klíče v OpenSSH (CZ)](guides/03-openssh-pqc/README.md) · [EN](guides/03-openssh-pqc/README.en.md) · [Runbook CZ](guides/03-openssh-pqc/RUNBOOK.md) / [EN](guides/03-openssh-pqc/RUNBOOK.en.md) | 19. 12. 2026 | OpenSSH 10.0p2, OpenSSL 3.5.10 |
| [04 – HAProxy s X25519MLKEM768 (CZ)](guides/04-haproxy-x25519mlkem768/README.md) · [EN](guides/04-haproxy-x25519mlkem768/README.en.md) · [Runbook CZ](guides/04-haproxy-x25519mlkem768/RUNBOOK.md) / [EN](guides/04-haproxy-x25519mlkem768/RUNBOOK.en.md) | 22. 12. 2026 | OpenSSL 3.5.10, HAProxy 3.0.11 |

## Co repozitář je a není

- Je to sbírka postupů, které prošly popsaným laboratorním testem. Skripty a logy jsou v adresáři `lab/` u každého návodu.
- Hybridní skupina se týká pouze výměny klíčů. Certifikát serveru a podpisy zůstávají klasické. Každý návod to říká výslovně.
- Návody jsou orientační, nejsou audit, hodnocení ani záruka. Použití je na vaše vlastní riziko; před nasazením na ostrý provoz je vyzkoušejte mimo ostrý provoz (viz upozornění výše).
- Příklady používají jen vyhrazené hodnoty: `example.com`, `192.0.2.0/24`, `2001:db8::/32`. Žádné klíče ani skutečné certifikáty.

## Opravy a příspěvky

Chybu v návodu nahlaste jako issue (bez citlivých údajů; issue je veřejné) nebo viz [SECURITY.md](SECURITY.md). Změny navrhujte jako pull request; o jejich přijetí rozhodují vlastníci repozitáře.

## Licence

Autor / uvedení autorství: RUQA (https://pqc.metelescu.cz).

Licence podle souborů: `*.sh`, `*.conf.example`, `*.cfg.example` a **úryvky kódu a příkazů v blocích kódu uvnitř návodů** jsou pod [MIT](LICENSE-CODE) (kopírujte bez uvádění autora, zachovejte jen oznámení o licenci, pokud přebíráte celý soubor). Ostatní texty (`*.md`, tedy i `VERIFIED.md` a `SECURITY.md`) jsou pod [CC BY 4.0](LICENSE). Soubory v `lab/logs/` jsou surové výstupy cizích nástrojů a autorství si neosobujeme. Znění licence CC BY 4.0 je převzato beze změn od Creative Commons.

Repozitář vede provozovatel služby pqc-ruqa (https://pqc.metelescu.cz). Kontakt a identifikační údaje provozovatele: https://pqc.metelescu.cz/kontakt

---

## English

Public guides for configuring hybrid ML-KEM key exchange in TLS 1.3 (X25519MLKEM768, OpenSSL, nginx and HAProxy) and in OpenSSH (mlkem768x25519-sha256). Each guide lists exact versions, the date of the last verification and what could not be verified.

> **Notice.** This repository contains orientational technical descriptions of procedures we tried in a lab on 14, 19 and 22 December 2026 with OpenSSL 3.5.10, nginx 1.30.9, HAProxy 3.0.11, OpenSSH 10.0p2 and Debian 13 (x86_64). It is not an audit or professional advice. Texts, scripts and examples are provided without warranty of any kind and you use them at your own risk. Try them in a test environment first and back up your current configuration. Other versions or systems may behave differently. This does not limit any liability that cannot be excluded by law.

### Guides

| Guide | Last verified | Versions |
|---|---|---|
| [01 – nginx with X25519MLKEM768 (EN)](guides/01-nginx-x25519mlkem768/README.en.md) · [CZ](guides/01-nginx-x25519mlkem768/README.md) · [Runbook EN](guides/01-nginx-x25519mlkem768/RUNBOOK.en.md) / [CZ](guides/01-nginx-x25519mlkem768/RUNBOOK.md) | 14 Dec 2026 | OpenSSL 3.5.10, nginx 1.30.9 |
| [02 – checking X25519MLKEM768 and the certificate chain (EN)](guides/02-overeni-pqc-tls/README.en.md) · [CZ](guides/02-overeni-pqc-tls/README.md) · [Runbook EN](guides/02-overeni-pqc-tls/RUNBOOK.en.md) / [CZ](guides/02-overeni-pqc-tls/RUNBOOK.md) | 19 Dec 2026 | OpenSSL 3.5.10 |
| [03 – hybrid key exchange in OpenSSH (EN)](guides/03-openssh-pqc/README.en.md) · [CZ](guides/03-openssh-pqc/README.md) · [Runbook EN](guides/03-openssh-pqc/RUNBOOK.en.md) / [CZ](guides/03-openssh-pqc/RUNBOOK.md) | 19 Dec 2026 | OpenSSH 10.0p2, OpenSSL 3.5.10 |
| [04 – HAProxy with X25519MLKEM768 (EN)](guides/04-haproxy-x25519mlkem768/README.en.md) · [CZ](guides/04-haproxy-x25519mlkem768/README.md) · [Runbook EN](guides/04-haproxy-x25519mlkem768/RUNBOOK.en.md) / [CZ](guides/04-haproxy-x25519mlkem768/RUNBOOK.md) | 22 Dec 2026 | OpenSSL 3.5.10, HAProxy 3.0.11 |

### What this repository is and is not

- A collection of procedures that passed the lab test described in each guide. Scripts and logs are in each guide's `lab/` directory.
- The hybrid group concerns the key exchange only. The server certificate and signatures stay classical. Every guide says so explicitly.
- The guides are orientational; they are not an audit, an assessment or a guarantee. You use them at your own risk; try them outside production before deploying to production (see the notice above).
- Examples use reserved values only: `example.com`, `192.0.2.0/24`, `2001:db8::/32`. No keys and no real certificates.

### Corrections and contributions

Report an error in a guide as an issue (without sensitive data; an issue is public) or see [SECURITY.md](SECURITY.md). Propose changes as a pull request; the repository owners decide whether to accept them.

### Licence

Attribution: RUQA (https://pqc.metelescu.cz).

Licence by file: `*.sh`, `*.conf.example`, `*.cfg.example` and **code and command snippets in code blocks inside the guides** are under [MIT](LICENSE-CODE) (copy freely; keep the licence notice only if you take a whole file). All other texts (`*.md`, including `VERIFIED.md` and `SECURITY.md`) are under [CC BY 4.0](LICENSE). Files in `lab/logs/` are raw output of third-party tools and we do not claim authorship. The CC BY 4.0 licence text is unchanged, as published by Creative Commons.

This repository is maintained by the operator of the pqc-ruqa service (https://pqc.metelescu.cz). Contact and identification details of the operator: https://pqc.metelescu.cz/kontakt
