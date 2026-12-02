#!/bin/sh
# One-time: puts a self-signed code-signing identity in the login keychain. macOS ties privacy grants to the
# signing identity, and an ad-hoc signature changes on every build.
set -e
NAME="Nunchi Local Signing"
if security find-certificate -c "$NAME" >/dev/null 2>&1; then echo "$NAME already exists"; exit 0; fi
DIR=$(mktemp -d)
trap 'rm -rf "$DIR"' EXIT
/usr/bin/openssl req -x509 -newkey rsa:2048 -nodes -days 3650 -subj "/CN=$NAME" \
  -addext "keyUsage=critical,digitalSignature" -addext "extendedKeyUsage=critical,codeSigning" \
  -keyout "$DIR/key.pem" -out "$DIR/cert.pem"
/usr/bin/openssl pkcs12 -export -inkey "$DIR/key.pem" -in "$DIR/cert.pem" -out "$DIR/id.p12" -passout pass:nunchi
security import "$DIR/id.p12" -k "$HOME/Library/Keychains/login.keychain-db" -P nunchi -T /usr/bin/codesign
echo "Created $NAME"
