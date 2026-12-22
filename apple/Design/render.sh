#!/bin/sh
# Renders the Alcove icon and launch mark SVGs into the asset catalogs. Needs rsvg-convert (brew install librsvg).
set -eu
cd "$(dirname "$0")/.."
r() { rsvg-convert -w "$2" -h "$2" "Design/$1" -o "$3"; }
mac=Mac/Assets.xcassets/AppIcon.appiconset
ios=iOS/Assets.xcassets
for s in 16 32 128 256 512; do
  r AppIcon-mac.svg "$s" "$mac/icon_$s.png"
  r AppIcon-mac.svg $((s * 2)) "$mac/icon_$s@2x.png"
done
r AppIcon.svg 1024 "$ios/AppIcon.appiconset/AppIcon-1024.png"
# iOS rejects alpha in the app icon.
magick "$ios/AppIcon.appiconset/AppIcon-1024.png" -background '#0C2464' -alpha remove -alpha off "$ios/AppIcon.appiconset/AppIcon-1024.png"
for x in 1 2 3; do r LaunchMark.svg $((96 * x)) "$ios/LaunchMark.imageset/LaunchMark@${x}x.png"; done
# The OAuth client's logo_uri points at this file on GitHub; keep the path.
r AppIcon.svg 256 Design/AppIcon-256.png
magick Design/AppIcon-256.png -alpha off Design/AppIcon-256.png
