#!/bin/bash
# Once, on the Mac that owns the release keys: puts what .github/workflows/release.yml needs into the repository's secrets.
# Asks for the Android keystore and its passwords; nothing is printed or kept. Needs `gh` signed in as the owner.
set -euo pipefail
R=ShazanZaidii/AirBridge; D=$HOME/.airbridge-release; mkdir -p "$D"; chmod 700 "$D"; umask 077
[ -f "$D/update-key.pem" ] || { echo "The key that signs the list of versions is missing: $D/update-key.pem" >&2; exit 1; }
# One certificate for every Mac release, made here once: macOS then keeps AirBridge's permissions over an update.
if [ ! -f "$D/mac-cert.p12" ]; then
  openssl rand -hex 20 > "$D/mac-cert.password"
  openssl req -x509 -newkey rsa:2048 -nodes -days 7300 -keyout "$D/k.pem" -out "$D/c.pem" -subj "/CN=AirBridge" \
    -addext "keyUsage=critical,digitalSignature" -addext "extendedKeyUsage=critical,codeSigning" -addext "basicConstraints=critical,CA:false" 2>/dev/null
  LEGACY=$(openssl pkcs12 -help 2>&1 | grep -q -- -legacy && echo -legacy || true)
  openssl pkcs12 -export $LEGACY -inkey "$D/k.pem" -in "$D/c.pem" -name AirBridge -out "$D/mac-cert.p12" -passout "file:$D/mac-cert.password"; rm "$D/k.pem" "$D/c.pem"
fi
[ "${1:-}" = --cert-only ] && exit 0
if [ "${1:-}" != --without-android ]; then # or: the owner signs each APK (tools/release/signed_apk.sh) and keeps that key
read -r -e -p "Android keystore (drag the .jks file here): " JKS; JKS=${JKS%"${JKS##*[![:space:]]}"}; JKS=${JKS#\'}; JKS=${JKS%\'}; JKS=${JKS//\\ / }
[ -f "$JKS" ] || { echo "No such file: $JKS" >&2; exit 1; }
read -r -p "Key alias: " ALIAS
read -r -s -p "Keystore password: " SP; echo
read -r -s -p "Key password (Enter if it is the same): " KP; echo; KP=${KP:-$SP}
base64 -i "$JKS" | gh secret set ANDROID_KEYSTORE_BASE64 -R $R
printf %s "$SP" | gh secret set ANDROID_KEYSTORE_PASSWORD -R $R
printf %s "$ALIAS" | gh secret set ANDROID_KEY_ALIAS -R $R
printf %s "$KP" | gh secret set ANDROID_KEY_PASSWORD -R $R
fi
gh secret set UPDATE_KEY -R $R < "$D/update-key.pem"
base64 -i "$D/mac-cert.p12" | gh secret set MAC_CERT_P12_BASE64 -R $R
tr -d '\n' < "$D/mac-cert.password" | gh secret set MAC_CERT_PASSWORD -R $R
echo; gh secret list -R $R
echo; echo "Keep a copy of $D somewhere safe: without update-key.pem no AirBridge out there accepts an update again."
