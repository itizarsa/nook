#!/usr/bin/env bash
# Packs the unsigned iOS Release build into out/Nook.ipa for AltStore.
# AltStore reads entitlements from each bundle's code signature to set up the App Group, so the Share
# Extension and the app get an ad-hoc signature that carries their entitlements files. AltStore re-signs both.
set -euo pipefail
cd "$(dirname "$0")/.."
src=${1:-build/Build/Products/Release-iphoneos/Nook.app}
app=out/Payload/Nook.app
rm -rf out/Payload out/Nook.ipa
mkdir -p out/Payload
cp -R "$src" out/Payload/
appex="$app/PlugIns/NookShare.appex"
[ -d "$appex" ] || { echo "error: $appex is missing" >&2; exit 1; }
codesign --force --sign - --entitlements Share/NookShare.entitlements "$appex"
codesign --force --sign - --entitlements iOS/Nook.entitlements "$app"
(cd out && zip -qry Nook.ipa Payload)
