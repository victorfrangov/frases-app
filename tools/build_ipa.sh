#!/bin/zsh
# Builds Frases.ipa without a signature, ready for you to sign with your own Apple account.
#   tools/build_ipa.sh
set -e
cd "${0:A:h}/.."
[[ -f App/Resources/deck.sqlite ]] || { echo "The deck is missing. Run tools/get_deck.sh first."; exit 1; }
BUILD="$(mktemp -d)"
trap 'rm -rf "$BUILD"' EXIT
xcodebuild -project Frases.xcodeproj -scheme Frases -destination 'generic/platform=iOS' \
    -derivedDataPath "$BUILD/DerivedData" -archivePath "$BUILD/Frases.xcarchive" CODE_SIGNING_ALLOWED=NO -quiet archive
mkdir -p "$BUILD/Payload" build
mv "$BUILD/Frases.xcarchive/Products/Applications/Frases.app" "$BUILD/Payload/"
(cd "$BUILD" && zip -qry Frases.ipa Payload)
mv "$BUILD/Frases.ipa" build/Frases.ipa
echo "Built build/Frases.ipa ($(( $(stat -f %z build/Frases.ipa) / 1000000 )) MB). Sign it before installing."
