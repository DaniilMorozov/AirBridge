#!/bin/sh
# Builds the one-file Windows downloads from this Mac (or any OS with the .NET 8 SDK):
#   AirBridge-Windows-x64.exe     most PCs (Intel and AMD)
#   AirBridge-Windows-ARM64.exe   PCs with a Snapdragon or other ARM chip
#   AirBridge-Windows-Widgets-x64.zip / -ARM64.zip   the Windows 11 widgets, fetched by AirBridge itself (WidgetFeed.cs)
# Each exe is a single self-contained AirBridge.exe (no .NET to install) that carries what has to sit next to it: the
# identity packages and Pro mirroring's server. Run from Downloads, it installs itself for the user (AirBridge/Install.cs).
# The widgets bring their own copy of .NET (40 MB) that most PCs can't use, so they are a separate asset of the release
# that AirBridge downloads only on a PC that can show them.
# Usage: tools/build_release_exe.sh [output folder] (default: ./dist)
set -e
cd "$(dirname "$0")/.."
OUT="${1:-$PWD/dist}"
mkdir -p "$OUT"
OUT="$(cd "$OUT" && pwd)"
python3 tools/make_identity_package.py
python3 tools/make_widgets_package.py
for rid in x64 arm64; do
  if [ $rid = arm64 ]; then plat=ARM64; else plat=x64; fi
  work="$OUT/onefile-$rid"
  extras="$work/extras"
  rm -rf "$work"
  mkdir -p "$extras/Identity" "$extras/ProMirror"
  cp AirBridge/Identity/AirBridge.Identity.msix AirBridge/Identity/AirBridge.Widgets.msix "$extras/Identity/"
  cp AirBridge/ProMirror/* "$extras/ProMirror/"
  dotnet publish AirBridge.Widgets/AirBridge.Widgets.csproj -c Release -r win-$rid --self-contained true \
    -p:EnableWindowsTargeting=true -p:Platform=$plat -o "$work/widgets" >/dev/null
  LC_ALL=C grep -aq 'packageName="AirBridge.Widgets"' "$work/widgets/AirBridge.Widgets.exe"
  rm -f "$OUT/AirBridge-Windows-Widgets-$plat.zip"
  ( cd "$work/widgets" && zip -qr -9 -X "$OUT/AirBridge-Windows-Widgets-$plat.zip" . )
  dotnet publish AirBridge/AirBridge.csproj -c Release -r win-$rid --self-contained true \
    -p:EnableWindowsTargeting=true -p:Platform=$plat -p:PublishSingleFile=true -p:IncludeNativeLibrariesForSelfExtract=true \
    -p:EnableCompressionInSingleFile=true -p:ExtrasDir="$extras" -o "$work/app" >/dev/null
  python3 tools/patch_apphost_manifest.py "$work/app/AirBridge.exe"
  cp "$work/app/AirBridge.exe" "$OUT/AirBridge-Windows-$plat.exe"
done
ls -l "$OUT"/AirBridge-Windows-*
