#!/bin/bash
# Build OpenSSL and nginx from source in a clean Debian 13 (trixie) container, as root.
# Output: /opt/openssl-${OPENSSL_VERSION} and /opt/nginx-${NGINX_VERSION}
set -euo pipefail

OPENSSL_VERSION="${OPENSSL_VERSION:-3.5.10}"
NGINX_VERSION="${NGINX_VERSION:-1.30.9}"
SRC=/usr/local/src
OSSL_PREFIX="/opt/openssl-${OPENSSL_VERSION}"
NGX_PREFIX="/opt/nginx-${NGINX_VERSION}"

apt-get update
apt-get install -y --no-install-recommends \
  build-essential perl libpcre2-dev zlib1g-dev curl ca-certificates gnupg iproute2

mkdir -p "$SRC" && cd "$SRC"

# --- OpenSSL: download and check the SHA-256 published next to the tarball ---
curl -fsSLO "https://github.com/openssl/openssl/releases/download/openssl-${OPENSSL_VERSION}/openssl-${OPENSSL_VERSION}.tar.gz"
curl -fsSLO "https://github.com/openssl/openssl/releases/download/openssl-${OPENSSL_VERSION}/openssl-${OPENSSL_VERSION}.tar.gz.sha256"
# The .sha256 file contains the hash (optionally followed by a file name).
echo "$(cut -d' ' -f1 "openssl-${OPENSSL_VERSION}.tar.gz.sha256")  openssl-${OPENSSL_VERSION}.tar.gz" | sha256sum -c -

# --- nginx: download and check the PGP signature ---
curl -fsSLO "https://nginx.org/download/nginx-${NGINX_VERSION}.tar.gz"
curl -fsSLO "https://nginx.org/download/nginx-${NGINX_VERSION}.tar.gz.asc"
export GNUPGHOME="$(mktemp -d)"
for k in $(curl -fsSL https://nginx.org/en/pgp_keys.html | grep -oE '/keys/[a-z0-9._-]+\.key' | sort -u); do
  curl -fsSL "https://nginx.org$k" | gpg --batch --import
done
gpg --batch --verify "nginx-${NGINX_VERSION}.tar.gz.asc" "nginx-${NGINX_VERSION}.tar.gz"
sha256sum "nginx-${NGINX_VERSION}.tar.gz"

# --- OpenSSL: also check the PGP signature (.asc) with the key from openssl-library.org ---
curl -fsSLO "https://github.com/openssl/openssl/releases/download/openssl-${OPENSSL_VERSION}/openssl-${OPENSSL_VERSION}.tar.gz.asc"
curl -fsSL -o openssl-pubkeys.asc https://openssl-library.org/source/pubkeys.asc
export GNUPGHOME="$(mktemp -d)"
gpg --batch --import openssl-pubkeys.asc
gpg --batch --verify "openssl-${OPENSSL_VERSION}.tar.gz.asc" "openssl-${OPENSSL_VERSION}.tar.gz"
gpg --batch --with-colons --fingerprint B146647E45A7B33947AB226B2A2C87D161692D40 | awk -F: '/^fpr:/ {print "OpenSSL primary key fingerprint: " $10; exit}'

# --- build OpenSSL (shared libraries, no documentation) ---
tar --no-same-owner -xzf "openssl-${OPENSSL_VERSION}.tar.gz"
cd "openssl-${OPENSSL_VERSION}"
./Configure --prefix="$OSSL_PREFIX" --libdir=lib no-docs
make -j"$(nproc)"
make install_sw install_ssldirs
cd "$SRC"

# --- build nginx against that OpenSSL ---
tar --no-same-owner -xzf "nginx-${NGINX_VERSION}.tar.gz"
cd "nginx-${NGINX_VERSION}"
./configure \
  --prefix="$NGX_PREFIX" \
  --sbin-path="$NGX_PREFIX/sbin/nginx" \
  --conf-path=/etc/nginx/nginx.conf \
  --pid-path=/run/nginx.pid \
  --error-log-path=/var/log/nginx/error.log \
  --http-log-path=/var/log/nginx/access.log \
  --with-http_ssl_module \
  --with-http_v2_module \
  --with-cc-opt="-I$OSSL_PREFIX/include" \
  --with-ld-opt="-L$OSSL_PREFIX/lib -Wl,-rpath,$OSSL_PREFIX/lib"
make -j"$(nproc)"
make install

echo "--- build done ---"
"$OSSL_PREFIX/bin/openssl" version
"$NGX_PREFIX/sbin/nginx" -V
