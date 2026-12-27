#!/bin/zsh
# Builds Frases, signs it with your Apple account and installs it on a connected iPhone.
# Progress already on the phone is kept.
#   tools/install.sh [device name or id]
set -e
cd "${0:A:h}/.."
BUILD="${FRASES_BUILD_DIR:-$TMPDIR/frases-build}"
xcodebuild -project Frases.xcodeproj -scheme Frases -configuration Release -destination 'generic/platform=iOS' \
    -derivedDataPath "$BUILD" -allowProvisioningUpdates -quiet build
APP="$BUILD/Build/Products/Release-iphoneos/Frases.app"
codesign --verify --strict "$APP"
echo "Built $(du -sh "$APP" | cut -f1 | tr -d ' ') app. Signature ends $(codesign -d --extract-certificates="$BUILD/cert" "$APP" 2>/dev/null; openssl x509 -inform der -in "$BUILD/cert0" -noout -enddate | cut -d= -f2)."
[[ -n "$1" ]] || { echo "Pass a device from: xcrun devicectl list devices"; exit 0; }
xcrun devicectl device install app --device "$1" "$APP"
