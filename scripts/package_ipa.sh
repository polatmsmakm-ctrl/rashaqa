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
# The CI build is unsigned, so the entitlements (the App Group shared with the widgets) are
# added here: the widget extension first, then the app. Re-signers read them from this signature.
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP_ENT="$ROOT/Rashaqa/Widgets/Rashaqa.entitlements"
EXT_ENT="$ROOT/RashaqaWidgets/RashaqaWidgets.entitlements"
if command -v codesign >/dev/null; then
    for EXT in "$STAGE/Payload/$APP_NAME"/PlugIns/*.appex; do
        [ -d "$EXT" ] || continue
        echo "Extension: $(basename "$EXT")"
        if [ -f "$EXT_ENT" ]; then
            codesign -f -s - --timestamp=none --entitlements "$EXT_ENT" "$EXT" || echo "::warning::could not sign $(basename "$EXT")"
        else
            codesign -f -s - --timestamp=none "$EXT" >/dev/null 2>&1 || true
        fi
    done
    if [ -f "$APP_ENT" ]; then
        codesign -f -s - --timestamp=none --entitlements "$APP_ENT" "$STAGE/Payload/$APP_NAME" || echo "::warning::could not sign the app"
    else
        codesign --force --sign - --timestamp=none "$STAGE/Payload/$APP_NAME" >/dev/null 2>&1 || true
    fi
fi
[ -d "$STAGE/Payload/$APP_NAME/PlugIns" ] || echo "::warning::no widget extension in the app (PlugIns missing)"

mkdir -p "$(dirname "$OUT")"
rm -f "$OUT"
OUT_ABS="$(cd "$(dirname "$OUT")" && pwd)/$(basename "$OUT")"
(cd "$STAGE" && zip -qry "$OUT_ABS" Payload)
rm -rf "$STAGE"

echo "IPA: $OUT ($(du -h "$OUT" | cut -f1))"
