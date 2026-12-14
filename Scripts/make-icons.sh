#!/bin/bash
# Dev-time tool: renders Design/AppIcon.svg into the asset catalog's AppIcon.appiconset
# the menu bar template images and the DMG background. Requires rsvg-convert (brew install librsvg).
# Usage: Scripts/make-icons.sh [--accent "#RRGGBB"]
set -euo pipefail
cd "$(dirname "$0")/.."
command -v rsvg-convert >/dev/null || { echo "rsvg-convert missing: brew install librsvg" >&2; exit 1; }

SRC=Design/AppIcon.svg
if [ "${1:-}" = "--accent" ]; then
  # Renders with a one-off accent without editing the source of truth.
  TMP=$(mktemp -d); sed -E "s/(\.accent \{ fill: )#[0-9A-Fa-f]{6}/\1${2}/" "$SRC" > "$TMP/AppIcon.svg"; SRC="$TMP/AppIcon.svg"
fi

CAT=Hush/Resources/Assets.xcassets
SET=$CAT/AppIcon.appiconset
mkdir -p "$SET"
rm -f "$SET"/*.png
echo '{ "info" : { "author" : "xcode", "version" : 1 } }' > "$CAT/Contents.json"

# size@scale -> pixel size
entries=""
for spec in 16:1 16:2 32:1 32:2 128:1 128:2 256:1 256:2 512:1 512:2; do
  pt=${spec%:*}; sc=${spec#*:}; px=$((pt*sc))
  name="icon_${pt}x${pt}@${sc}x.png"
  rsvg-convert -w $px -h $px "$SRC" -o "$SET/$name"
  entries+="    { \"filename\" : \"$name\", \"idiom\" : \"mac\", \"scale\" : \"${sc}x\", \"size\" : \"${pt}x${pt}\" },"$'\n'
done
printf '{\n  "images" : [\n%s\n  ],\n  "info" : { "author" : "xcode", "version" : 1 }\n}\n' "${entries%,$'\n'}" > "$SET/Contents.json"
echo "App icon written to $SET"

# Menu bar template images (18pt canvas, @1x/@2x/@3x not needed on macOS: 1x and 2x)
for state in MenuBarFilled MenuBarHollow; do
  IS="$CAT/$state.imageset"; mkdir -p "$IS"; rm -f "$IS"/*.png
  src="Design/$state.svg"
  rsvg-convert -w 18 -h 18 "$src" -o "$IS/$state.png"
  rsvg-convert -w 36 -h 36 "$src" -o "$IS/$state@2x.png"
  cat > "$IS/Contents.json" <<J
{
  "images" : [
    { "filename" : "$state.png", "idiom" : "universal", "scale" : "1x" },
    { "filename" : "$state@2x.png", "idiom" : "universal", "scale" : "2x" }
  ],
  "info" : { "author" : "xcode", "version" : 1 },
  "properties" : { "template-rendering-intent" : "template" }
}
J
done
echo "Menu bar images written"

# DMG window background (640x420 pt), 1x+2x in one TIFF so Finder picks the
# right one. Scripts/release.sh uses the committed TIFF, so it needs no librsvg.
TMP_BG=$(mktemp -d)
rsvg-convert -w 640 -h 420 Design/DMGBackground.svg -o "$TMP_BG/bg.png"
rsvg-convert -w 1280 -h 840 Design/DMGBackground.svg -o "$TMP_BG/bg@2x.png"
tiffutil -cathidpicheck "$TMP_BG/bg.png" "$TMP_BG/bg@2x.png" -out Design/DMGBackground.tiff 2>/dev/null
rm -rf "$TMP_BG"
echo "DMG background written to Design/DMGBackground.tiff"
