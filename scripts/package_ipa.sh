#!/bin/bash
# Wraps a built .app into an .ipa for sideloading (Sideloadly, AltStore, SideStore ...).
#   scripts/package_ipa.sh <Rashaqa.app> <out.ipa>
set -euo pipefail

APP="$1"
OUT="$2"

[ -d "$APP" ] || { echo "App not found: $APP"; exit 1; }
STAGE="$(mktemp -d)"
mkdir -p "$STAGE/Payload"
cp -R "$APP" "$STAGE/Payload/"
APP_NAME="$(basename "$APP")"

find "$STAGE/Payload/$APP_NAME" -name "_CodeSignature" -type d -prune -exec rm -rf {} +
find "$STAGE/Payload/$APP_NAME" -name ".DS_Store" -delete

# Ad-hoc signature; Sideloadly replaces it with the signature of your Apple ID.
if command -v codesign >/dev/null; then
    codesign --force --sign - --timestamp=none "$STAGE/Payload/$APP_NAME" >/dev/null 2>&1 || true
fi

mkdir -p "$(dirname "$OUT")"
rm -f "$OUT"
OUT_ABS="$(cd "$(dirname "$OUT")" && pwd)/$(basename "$OUT")"
(cd "$STAGE" && zip -qry "$OUT_ABS" Payload)
rm -rf "$STAGE"

echo "IPA: $OUT ($(du -h "$OUT" | cut -f1))"
