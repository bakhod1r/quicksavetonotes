#!/bin/sh
# Optional: create a local code signing certificate, so that the Accessibility grant survives rebuilds.
# Usage: scripts/setup-signing.sh [--trust]
set -eu
NAME="SaveToNotes Local"
KEYCHAIN="$HOME/Library/Keychains/login.keychain-db"
# the system LibreSSL writes PKCS#12 files that "security import" can read; OpenSSL 3 defaults do not
OPENSSL=/usr/bin/openssl

TRUST=
case "$#:${1:-}" in
  0:) ;;
  1:--trust) TRUST=1 ;;
  *) echo "Usage: $0 [--trust]" >&2; exit 2 ;;
esac

EXISTS=
if security find-identity -p codesigning | grep -qF "\"$NAME\""; then EXISTS=1; fi
REMOVE="security delete-identity -t -c \"$NAME\" \"$KEYCHAIN\""
if [ -n "$EXISTS" ] && [ -z "$TRUST" ]; then
  echo "'$NAME' already exists. Nothing to do. To remove it:"
  echo "  $REMOVE"
  exit 0
fi

echo "This will:"
if [ -z "$EXISTS" ]; then
  echo "- create a self-signed code signing certificate '$NAME', valid for 10 years"
  echo "- import it and its private key into $KEYCHAIN, usable by /usr/bin/codesign"
  echo "- write temporary files to a new private directory; the key files are emptied afterwards"
fi
[ -z "$TRUST" ] || echo "- trust the certificate for code signing for your user (macOS asks for your password)"
printf 'Continue? [y/N] '
read -r answer || answer=
case "$answer" in
  y|Y|yes) ;;
  *) echo "Cancelled, nothing changed."; exit 1 ;;
esac

umask 077
DIR="$(mktemp -d)"
# nothing is deleted; the files holding the private key are overwritten with nothing
trap ': > "$DIR/key.pem"; : > "$DIR/identity.p12"' EXIT
trap 'exit 1' HUP INT TERM

if [ -z "$EXISTS" ]; then
  cat > "$DIR/openssl.cnf" <<CNF
[req]
distinguished_name = name
x509_extensions = codesign
prompt = no
[name]
CN = $NAME
[codesign]
basicConstraints = critical, CA:false
keyUsage = critical, digitalSignature
extendedKeyUsage = critical, codeSigning
CNF
  "$OPENSSL" req -x509 -newkey rsa:2048 -nodes -sha256 -days 3650 -config "$DIR/openssl.cnf" \
    -keyout "$DIR/key.pem" -out "$DIR/cert.pem" 2>/dev/null
  # one-time password for the transfer file
  P12_PASS="$("$OPENSSL" rand -hex 16)"
  export P12_PASS
  "$OPENSSL" pkcs12 -export -name "$NAME" -inkey "$DIR/key.pem" -in "$DIR/cert.pem" \
    -certpbe PBE-SHA1-3DES -keypbe PBE-SHA1-3DES -macalg sha1 -passout env:P12_PASS -out "$DIR/identity.p12"
  security import "$DIR/identity.p12" -k "$KEYCHAIN" -f pkcs12 -P "$P12_PASS" -T /usr/bin/codesign
else
  security find-certificate -c "$NAME" -p "$KEYCHAIN" > "$DIR/cert.pem"
fi
[ -z "$TRUST" ] || security add-trusted-cert -r trustRoot -p codeSign -k "$KEYCHAIN" "$DIR/cert.pem"

echo "Done. Temporary files are in $DIR (key files emptied)."
echo "Next: tccutil reset Accessibility local.savetonotes   (once, clears the old grant)"
echo "      ./install.sh, then enable SaveToNotes in Accessibility."
echo "To remove the certificate:"
echo "  $REMOVE"
