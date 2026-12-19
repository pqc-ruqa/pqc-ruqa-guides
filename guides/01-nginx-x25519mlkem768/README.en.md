# Guide 1: nginx with the hybrid group X25519MLKEM768

> **Last verified: 14 December 2026** · OpenSSL **3.5.10** · nginx **1.30.9** (stable) · Debian 13 (trixie), x86_64 · details: [VERIFIED.md](VERIFIED.md)
> Česká verze: [README.md](README.md)
> Operational runbook: [RUNBOOK.en.md](RUNBOOK.en.md)
>
> **Notice.** This guide is an orientational technical description of a procedure we tried in a lab on 14 December 2026 with OpenSSL 3.5.10, nginx 1.30.9 and Debian 13 (x86_64). It is not an audit or professional advice. Texts, scripts and examples are provided without warranty of any kind and you use them at your own risk. Try them in a test environment first and back up your current configuration. Other versions or systems may behave differently. This does not limit any liability that cannot be excluded by law.

## What this guide covers and what it does not

**Covers:** configuring nginx to offer the hybrid key-exchange group **X25519MLKEM768** (X25519 + ML-KEM-768, RFC 10024, Proposed Standard, August 2026) in TLS 1.3, and checking the result with `openssl s_client`, including a check of the certificate chain.

**Does not cover – important limits:**

- The hybrid group protects **the key exchange only**. **The server certificate and its signature stay classical** (ECDSA P-256 in the lab). Authentication of the server is therefore not post-quantum.
- TLS 1.2 does not get the hybrid group. Only TLS 1.3 does.
- The hybrid group is used only if the client supports it too. Otherwise a classical group (X25519, P-256) is negotiated.
- This guide is orientational and is not an audit or a guarantee. You use it at your own risk; try it outside production before deploying it to production (see the notice above). Other systems or versions may behave differently.

## Requirements

- **OpenSSL ≥ 3.5.** ML-KEM is built in; no extra provider is needed. Only 3.5.10 was tested in the lab.
- **nginx must be built against that OpenSSL.** Check `nginx -V`: the `built with OpenSSL` line must show version 3.5 or higher. Distribution packages depend on the distribution and are not covered here (NOT VERIFIED).
- Use a current stable nginx. On the day of verification this was 1.30.9; the release of 9 December 2026 contains fixes that the publisher marked as Security, see [CHANGES-1.30](https://nginx.org/en/CHANGES-1.30). Do not use older releases such as 1.30.7. Before deploying, check whether a newer version has been released.
- A root account in a clean Debian 13 (container or VM) with internet access, about 10 minutes.

## 1. Build OpenSSL and nginx

The full procedure is in [lab/build.sh](lab/build.sh). Key steps (shortened listing; the script additionally uses `--batch` for gpg and `--no-same-owner` for tar):

```bash
# OpenSSL: download and check the SHA-256 published next to the archive
curl -fsSLO https://github.com/openssl/openssl/releases/download/openssl-3.5.10/openssl-3.5.10.tar.gz
curl -fsSLO https://github.com/openssl/openssl/releases/download/openssl-3.5.10/openssl-3.5.10.tar.gz.sha256
echo "$(cut -d' ' -f1 openssl-3.5.10.tar.gz.sha256)  openssl-3.5.10.tar.gz" | sha256sum -c -
# The .sha256 file comes from the same place as the archive, so it protects against damage in transit, not against substitution.
# Therefore also check the PGP signature (.asc) with the key from https://openssl-library.org/source/pubkeys.asc
curl -fsSLO https://github.com/openssl/openssl/releases/download/openssl-3.5.10/openssl-3.5.10.tar.gz.asc
curl -fsSL -o openssl-pubkeys.asc https://openssl-library.org/source/pubkeys.asc
gpg --import openssl-pubkeys.asc
gpg --verify openssl-3.5.10.tar.gz.asc openssl-3.5.10.tar.gz

# nginx: download and check the PGP signature (keys from https://nginx.org/en/pgp_keys.html)
curl -fsSLO https://nginx.org/download/nginx-1.30.9.tar.gz
curl -fsSLO https://nginx.org/download/nginx-1.30.9.tar.gz.asc
# import the keys listed at https://nginx.org/en/pgp_keys.html (e.g. https://nginx.org/keys/arut.key) into gpg
for k in $(curl -fsSL https://nginx.org/en/pgp_keys.html | grep -oE '/keys/[a-z0-9._-]+\.key' | sort -u); do
  curl -fsSL "https://nginx.org$k" | gpg --import
done
gpg --verify nginx-1.30.9.tar.gz.asc nginx-1.30.9.tar.gz

# OpenSSL into its own prefix
tar xzf openssl-3.5.10.tar.gz && cd openssl-3.5.10
./Configure --prefix=/opt/openssl-3.5.10 --libdir=lib no-docs
make -j"$(nproc)" && make install_sw install_ssldirs && cd ..

# nginx against that OpenSSL
tar xzf nginx-1.30.9.tar.gz && cd nginx-1.30.9
./configure --prefix=/opt/nginx-1.30.9 --sbin-path=/opt/nginx-1.30.9/sbin/nginx \
  --conf-path=/etc/nginx/nginx.conf --pid-path=/run/nginx.pid \
  --error-log-path=/var/log/nginx/error.log --http-log-path=/var/log/nginx/access.log \
  --with-http_ssl_module --with-http_v2_module \
  --with-cc-opt="-I/opt/openssl-3.5.10/include" \
  --with-ld-opt="-L/opt/openssl-3.5.10/lib -Wl,-rpath,/opt/openssl-3.5.10/lib"
make -j"$(nproc)" && make install
```

Check:

```text
$ /opt/nginx-1.30.9/sbin/nginx -V 2>&1 | head -4
nginx version: nginx/1.30.9
built by gcc 14.2.0 (Debian 14.2.0-19)
built with OpenSSL 3.5.10 1 Dec 2026
TLS SNI support enabled
```

In the lab the nginx signature was checked with keys downloaded from [https://nginx.org/en/pgp_keys.html](https://nginx.org/en/pgp_keys.html); release 1.30.9 was signed by the key available at [https://nginx.org/keys/arut.key](https://nginx.org/keys/arut.key). The key and the archive come from the same server, so this is trust on first use (TOFU): the check shows that the archive matches the key from this server, but it does not rule out that the server itself was substituted. The page nginx.org/en/pgp_keys.html lists links to the keys but no fingerprints. The fingerprint of the key from the lab is in [VERIFIED.md](VERIFIED.md): `4338 7825 DDB1 BB97 EC36 BA5D 007C 8D7C 15D8 7369`. If you need more assurance, obtain the fingerprint another way (for example from your distribution maintainer or another source) and compare it with this one. Such a comparison was not done in the lab (NOT VERIFIED).

The same applies to OpenSSL: the key from https://openssl-library.org/source/pubkeys.asc comes from the publisher's website, so this is trust on first use as well. Fingerprint of the OpenSSL primary key from the lab: `B146 647E 45A7 B339 47AB 226B 2A2C 87D1 6169 2D40` (matches the fingerprint stated on openssl-library.org/source; the key and the signature come from the same publisher).

Keep your old nginx in place (different prefix) in case you need to go back.

## 2. Configuration

Full verified file: [lab/nginx.conf.example](lab/nginx.conf.example). In the lab, `test.sh` inserted the line `user root;` into it before starting, because of the sandbox; do not use this line in production. The server blocks on ports 8443 and 9443–9446 are for the lab only and do not belong in a production configuration. The relevant server block:

```nginx
server {
    listen 443 ssl;
    listen [::]:443 ssl;
    http2 on;
    server_name example.com;

    ssl_certificate     /etc/nginx/tls/fullchain.pem;   # server + intermediate
    ssl_certificate_key /etc/nginx/tls/privkey.pem;   # chmod 600, owner root

    ssl_protocols TLSv1.2 TLSv1.3;

    # hybrid first, X25519 and P-256 as fall-back for clients without hybrid
    ssl_ecdh_curve X25519MLKEM768:X25519:prime256v1;
}
```

Notes:

- `ssl_ecdh_curve` is a colon-separated list. The list defines which groups the server accepts. In the lab we tried the original and the reversed order of the list, with and without `ssl_prefer_server_ciphers on`, and an OpenSSL client with different `-groups` orders: the negotiated group was always the first one the client listed that the server had in its list. Neither the order in `ssl_ecdh_curve` nor `ssl_prefer_server_ciphers` changed the result in these combinations (see test 10 in [lab/logs/](lab/logs/)). Clients other than OpenSSL 3.5.10 were not tried (NOT VERIFIED).
- According to the nginx documentation ([ssl_ecdh_curve](https://nginx.org/en/docs/http/ngx_http_ssl_module.html#ssl_ecdh_curve)), for ECDSA certificates the curve used in the certificate must be included in the list. In the lab the certificate used P-256, which is in the list. Certificates with another curve were not tried (NOT VERIFIED).
- nginx can also set the group list with the `ssl_conf_command Groups` directive; this guide uses `ssl_ecdh_curve`.
- Protect the private key file: `chmod 600 /etc/nginx/tls/privkey.pem`, owner root. In the lab the key had mode `-rw-------` and owner root (test 13).
- In the lab, nginx **without** this directive also negotiated X25519MLKEM768 (the OpenSSL 3.5 default list). The directive makes the choice explicit, so it does not rely on library defaults.
- To listen on specific addresses, use the documentation ranges, e.g. `listen 192.0.2.10:443 ssl;` and `listen [2001:db8::10]:443 ssl;`. The lab listened on all addresses; specific addresses were not tried (NOT VERIFIED).
- The client key share is larger than with X25519 alone (per RFC 10024: 1184 B ML-KEM-768 + 32 B X25519; not measured in the lab). Some network devices have trouble with a large ClientHello. If users report slow or failing connections, run the test from step 3 from their network (NOT VERIFIED, not tried in the lab).

Check and load:

```bash
/opt/nginx-1.30.9/sbin/nginx -t
/opt/nginx-1.30.9/sbin/nginx -s reload     # reload was not tested in the lab; there nginx was started with this configuration from the beginning
```

## 3. Check that the hybrid group was negotiated

You need a client with OpenSSL ≥ 3.5. The samples below come from the lab (server `example.com`, certificate from a lab CA).

**a) Hybrid requested by the client**

```bash
openssl s_client -connect example.com:443 -servername example.com -tls1_3 -groups X25519MLKEM768 </dev/null
```

Look for:

```text
Negotiated TLS1.3 group: X25519MLKEM768
Protocol: TLSv1.3
Peer signature type: ecdsa_secp256r1_sha256
```

The **`Negotiated TLS1.3 group`** line shows which group was negotiated. `Peer signature type` shows that the server signature is classical (ECDSA). This is expected: the hybrid group concerns only the key exchange.

**b) Fall-back for a client without hybrid (negative test)**

```bash
openssl s_client -connect example.com:443 -servername example.com -tls1_3 -groups X25519 </dev/null
```

In the lab the output had `Peer Temp Key: X25519, 253 bits` and no `Negotiated TLS1.3 group` line. So classical groups show up as `Peer Temp Key`, the hybrid group as `Negotiated TLS1.3 group`.

**c) Client without `-groups`**

```bash
openssl s_client -connect example.com:443 -servername example.com -tls1_3 </dev/null
```

OpenSSL 3.5 as a client offered the hybrid group on its own and the result was `X25519MLKEM768`.

**d) TLS 1.2**

```bash
openssl s_client -connect example.com:443 -servername example.com -tls1_2 </dev/null
```

In the lab: `Protocol: TLSv1.2`, cipher `ECDHE-ECDSA-AES256-GCM-SHA384`, no mention of ML-KEM. The hybrid group exists only in TLS 1.3.

**e) Client offers only a group that is not in the server's list**

```bash
openssl s_client -connect example.com:443 -servername example.com -tls1_3 -groups secp384r1 </dev/null
```

In the lab the connection ended with `ssl/tls alert handshake failure`. A server with `ssl_ecdh_curve X25519MLKEM768:X25519:prime256v1` refuses a client that supports only groups outside this list. Keep this in mind when shortening the list.

**f) curl**

```bash
curl -sv --curves X25519MLKEM768 https://example.com/ -o /dev/null
```

In the lab (curl 8.14.1 with OpenSSL 3.5.10): `SSL connection using TLSv1.3 / TLS_AES_256_GCM_SHA384 / X25519MLKEM768 / id-ecPublicKey`. Whether curl supports the hybrid group depends on the TLS library it was built with.

Full test run: [lab/test.sh](lab/test.sh), output: [lab/logs/](lab/logs/). The logs are raw output of third-party tools (gpg, curl, openssl); messages in them come from those tools and are not our statements.

## 4. Checking the certificate chain: `openssl s_client -showcerts`

The hybrid group has no effect on the chain. A chain problem (missing intermediate, wrong order, expired certificate) shows up for clients regardless of the key exchange, so check it separately.

```bash
openssl s_client -connect example.com:443 -servername example.com -tls1_3 -showcerts </dev/null > showcerts.txt
```

The output has a `Certificate chain` section. Example from the lab (lab CA, not a real chain):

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

How to read it:

- `s:` is the subject, `i:` the issuer. The issuer of certificate 0 must be the subject of certificate 1, and so on.
- The server should send the **server certificate + intermediate certificates**. It does not need to send the root CA and usually does not. That is why you see 2 certificates here.
- `sigalg` and `PKEY` show the algorithms inside the certificates. In the sample they are classical (ECDSA P-256). The hybrid group in TLS does not change that.
- `v:` is the validity period. An expired certificate in the chain breaks the connection.
- At the end look for `Verification: OK` / `Verify return code: 0 (ok)`. The root is looked up in the client's trust store; in the lab it was supplied with `-CAfile root.pem`. `root.pem` is the certificate of the lab root CA, created at test time by [lab/gen-certs.sh](lab/gen-certs.sh). For a real server, use a root CA you trust, or omit `-CAfile` if the root is in the client's system trust store.

Split the chain into files and check each certificate:

```bash
awk '/BEGIN CERTIFICATE/{n++; on=1} on{print > ("c" n ".pem")} /END CERTIFICATE/{on=0; close("c" n ".pem")}' showcerts.txt
for f in c1.pem c2.pem; do
  openssl x509 -in $f -noout -subject -issuer -dates -ext basicConstraints
done
# root.pem = root CA (in the lab, the lab CA from lab/gen-certs.sh)
openssl verify -CAfile root.pem -untrusted c2.pem -show_chain -verify_hostname example.com c1.pem
```

In the lab:

```text
c1.pem: OK
Chain:
depth=0: CN=example.com (untrusted)
depth=1: O=Example Lab, CN=Example Lab Issuing CA (untrusted)
depth=2: O=Example Lab, CN=Example Lab Root CA
```

Typical error when the server does not send the intermediate (verified in the lab by verifying the server certificate alone, without the intermediate):

```text
error 20 at 0 depth lookup: unable to get local issuer certificate
```

Fix: in `ssl_certificate` use a file that contains the server certificate followed by the intermediate certificates (`fullchain.pem` in the lab).

Note on samples: `-showcerts` output from a real server contains names and serial numbers. Before pasting it anywhere, review it and replace your own data with placeholders.

## 5. Rolling back

1. Set classical groups only, explicitly: `ssl_ecdh_curve X25519:prime256v1;`. **Do not delete the `ssl_ecdh_curve` line**: without it the OpenSSL 3.5 default list applies, and that list includes the hybrid group. In the lab, a server without the directive negotiated `X25519MLKEM768` (test 12).
2. `nginx -t`, then load the configuration (`nginx -s reload`).
3. Check the rollback:
```bash
openssl s_client -connect example.com:443 -servername example.com -tls1_3 -groups X25519MLKEM768:X25519 </dev/null
```
   In the lab (server with `ssl_ecdh_curve X25519:prime256v1;`) the result was `Peer Temp Key: X25519, 253 bits` and the hybrid group was not negotiated, also for a client without `-groups` (test 11).
4. If there are problems, start the previous nginx from its own prefix.

In the lab the state with `ssl_ecdh_curve X25519:prime256v1;` ran as a separate server on port 9443; switching by reload on a running server was not tested (NOT VERIFIED).

## Not tried in the lab (NOT VERIFIED)

- Docker/Podman: the lab ran in a clean Debian 13 root filesystem started with bubblewrap (see [VERIFIED.md](VERIFIED.md)).
- Distribution nginx packages, other operating systems and architectures than x86_64.
- Browsers and clients other than OpenSSL 3.5.10 and curl 8.14.1.
- Network devices between client and server, HelloRetryRequest, reload on a running server, specific IPs in `listen`.

## Licence

Attribution: RUQA (https://pqc.metelescu.cz). The guide text is licensed under CC BY 4.0 ([LICENSE](../../LICENSE)). Code and command snippets in code blocks, scripts and example configuration are under MIT ([LICENSE-CODE](../../LICENSE-CODE)).
