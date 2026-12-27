#!/bin/zsh
# Downloads the packed deck (133 MB): the sentences and their recordings. It's too big to keep in git.
set -e
cd "${0:A:h}/.."
DOWNLOAD="$(mktemp)"
trap 'rm -f "$DOWNLOAD"' EXIT
curl -fL --progress-bar -o "$DOWNLOAD" https://github.com/victorfrangov/frases-app/releases/download/v1.0/deck.sqlite
echo "9b36a7fa483d23e7bde7b8579e89b3a2e4060c7884704f708f365ffab2f990f7  $DOWNLOAD" | shasum -a 256 -c --quiet
mkdir -p App/Resources
cp "$DOWNLOAD" App/Resources/deck.sqlite
echo "The deck is ready. You can build Frases now."
