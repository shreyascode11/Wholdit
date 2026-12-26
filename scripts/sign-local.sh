#!/bin/sh
# Signs an app that was built on this Mac, with a certificate that only this Mac knows.
#   scripts/sign-local.sh <app>
# macOS gives permissions such as Accessibility to a signature. Without a certificate every build has a new one,
# and the switch in System Settings stays on for a version that is gone. The certificate is made once and lives in
# a keychain of its own in .signing, which is never committed. Nothing on this Mac is told to trust it.
# It's no good for giving the app to others: scripts/release.sh is for that.
set -e
cd "$(dirname "$0")/.."
APP=$1
DIR=$PWD/.signing
KEYCHAIN=$DIR/wholdit.keychain-db
if [ ! -f "$DIR/ready" ]; then
  umask 077
  rm -rf "$DIR"
  mkdir "$DIR"
  WORK=$(mktemp -d)
  trap 'rm -rf "$WORK"' EXIT
  /usr/bin/openssl rand -hex 24 > "$DIR/password"
  cat > "$WORK/request" <<R
[req]
distinguished_name = name
x509_extensions = use
prompt = no
[name]
CN = Wholdit Local Build
[use]
basicConstraints = critical, CA:false
keyUsage = critical, digitalSignature
extendedKeyUsage = critical, codeSigning
R
  /usr/bin/openssl req -x509 -newkey rsa:2048 -nodes -days 7300 -config "$WORK/request" -keyout "$WORK/key" -out "$DIR/certificate.pem" 2>/dev/null
  /usr/bin/openssl pkcs12 -export -inkey "$WORK/key" -in "$DIR/certificate.pem" -out "$WORK/both" -passout "file:$DIR/password"
  security create-keychain -p "$(cat "$DIR/password")" "$KEYCHAIN"
  security set-keychain-settings "$KEYCHAIN"
  security import "$WORK/both" -f pkcs12 -k "$KEYCHAIN" -P "$(cat "$DIR/password")" -T /usr/bin/codesign >/dev/null
  security set-key-partition-list -S apple-tool:,apple: -s -k "$(cat "$DIR/password")" "$KEYCHAIN" >/dev/null 2>&1
  touch "$DIR/ready"
fi
ID=$(/usr/bin/openssl x509 -in "$DIR/certificate.pem" -noout -fingerprint -sha1 | sed 's/.*=//; s/://g')
# Already done, and nothing was built since.
if codesign --verify --deep --strict -R="certificate leaf = H\"$ID\"" "$APP" 2>/dev/null; then exit 0; fi
security unlock-keychain -p "$(cat "$DIR/password")" "$KEYCHAIN"
for LIBRARY in "$APP"/Contents/MacOS/*.dylib; do
  [ -e "$LIBRARY" ] && codesign --force --keychain "$KEYCHAIN" --sign "$ID" "$LIBRARY" 2>/dev/null
done
codesign --force --preserve-metadata=entitlements,flags --keychain "$KEYCHAIN" --sign "$ID" "$APP" 2>/dev/null
codesign --verify --deep --strict "$APP"
