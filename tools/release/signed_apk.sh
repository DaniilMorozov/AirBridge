#!/bin/bash
# The owner signed the Android app (Android Studio: Build > Generate Signed APK, sideloadRelease): checks it and puts it into a
# draft release, where .github/workflows/release.yml takes it from. tools/release/signed_apk.sh <file.apk> [--check]
set -euo pipefail
APK=$1; R=ShazanZaidii/AirBridge
CERT=0e13b2dde1f0d898b9bd1220c356160b13cbfedc159c93da93deeb84376eb99b # the AirBridge already on people's phones
T=$(ls -d "${ANDROID_HOME:-$HOME/Library/Android/sdk}"/build-tools/* | sort -V | tail -1)
V=$(sed -n 's/.*versionName = "\(.*\)"/\1/p' "$(dirname "$0")/../../android/app/build.gradle.kts")
"$T/apksigner" verify --print-certs "$APK" | grep -q "$CERT" || { echo "Signed with another key than the AirBridge people have" >&2; exit 1; }
B=$("$T/aapt2" dump badging "$APK")
grep -q "versionName='$V'" <<< "$B" || { echo "Not version $V: $(head -1 <<< "$B")" >&2; exit 1; }
! grep -q application-debuggable <<< "$B" || { echo "This is a debug build" >&2; exit 1; }
grep -q REQUEST_INSTALL_PACKAGES <<< "$B" || { echo "This is the Play variant: it has no updater. Choose sideloadRelease" >&2; exit 1; }
echo "$V, signed with the right key"
[ "${2:-}" = --check ] && exit 0
D=$(mktemp -d); trap 'rm -r "$D"' EXIT; cp "$APK" "$D/AirBridge-Android.apk"
gh release view "v$V" -R $R >/dev/null 2>&1 || gh release create "v$V" -R $R --draft --title "AirBridge $V (being made)" --notes "The signed Android app waits here."
gh release upload "v$V" -R $R "$D/AirBridge-Android.apk" --clobber
