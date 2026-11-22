#!/bin/bash
# Crea in dist/ lo zip da distribuire: universale, firma ad-hoc, nessun certificato personale.
set -euo pipefail
cd "$(dirname "$0")"
ROOT="$(cd .. && pwd)"
VERSION=$(sed -n 's/^VERSION="\(.*\)"$/\1/p' build.sh)
STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT
APP="$STAGE/Verticar.app"

VERTICAR_OUT="$APP" VERTICAR_ARCHS="arm64 x86_64" VERTICAR_IDENTITY="-" ./build.sh >/dev/null

# Controlli: se uno fallisce non viene creato lo zip
codesign --verify --strict "$APP"
SIG="$(codesign -dvv "$APP" 2>&1)"
[[ "$SIG" == *"Signature=adhoc"* ]] || { echo "ERRORE: la firma non è ad-hoc"; exit 1; }
if grep -raqF -e "$HOME" -e "Apple Development:" "$APP"; then
  echo "ERRORE: l'app contiene dati personali"; exit 1
fi

mkdir -p "$ROOT/dist"
ZIP="Verticar-$VERSION-universal.zip"
ditto -c -k --norsrc --noextattr --keepParent "$APP" "$ROOT/dist/$ZIP"
(cd "$ROOT/dist" && shasum -a 256 "$ZIP" > SHA256SUMS.txt)
echo "Creato: dist/$ZIP"
