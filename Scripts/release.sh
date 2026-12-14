#!/bin/bash
# Builds an early-access DMG: clean universal Release build, ad-hoc signature
# (no Apple Developer account, so NOT notarized), styled window with an
# Applications shortcut, SHA-256. Packaging drives Finder, so run it logged in.
# Usage: Scripts/release.sh
set -euo pipefail
cd "$(dirname "$0")/.."

command -v xcodegen >/dev/null || { echo "xcodegen missing: brew install xcodegen" >&2; exit 1; }
if ! xcodebuild -version >/dev/null 2>&1; then
  export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
fi

OUT=build/release
DERIVED=$OUT/DerivedData
STAGE=$OUT/dmg
rm -rf "$OUT"
mkdir -p "$STAGE"

xcodegen generate --quiet

# - CODE_SIGN_INJECT_BASE_ENTITLEMENTS=NO keeps the debugging entitlement
#   (get-task-allow) out of the shipped app.
# - Stripping removes debug symbols, which carry local paths (and so the builder's
#   user name). The check after signing fails the release if any are left.
xcodebuild -project Hush.xcodeproj -scheme Hush -configuration Release \
  -destination 'generic/platform=macOS' -derivedDataPath "$DERIVED" -quiet \
  ARCHS="arm64 x86_64" ONLY_ACTIVE_ARCH=NO \
  CODE_SIGN_IDENTITY=- CODE_SIGN_INJECT_BASE_ENTITLEMENTS=NO \
  DEPLOYMENT_POSTPROCESSING=YES STRIP_INSTALLED_PRODUCT=YES \
  clean build

APP=$STAGE/Hush.app
ditto "$DERIVED/Build/Products/Release/Hush.app" "$APP"

# Final ad-hoc signature with Hardened Runtime.
codesign --force --sign - --options runtime \
  --entitlements Hush/Resources/Hush.entitlements "$APP"
codesign --verify --strict --deep "$APP"

if LC_ALL=C grep -rqaF -e "$HOME" -e "$PWD" "$APP"; then
  echo "Local paths found inside Hush.app, not packaging." >&2; exit 1
fi

ARCHS_BUILT=$(lipo -archs "$APP/Contents/MacOS/Hush")
for arch in arm64 x86_64; do
  [[ " $ARCHS_BUILT " == *" $arch "* ]] || { echo "Missing $arch slice (got: $ARCHS_BUILT)" >&2; exit 1; }
done

VERSION=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP/Contents/Info.plist")
DMG=Hush-$VERSION.dmg
ln -s /Applications "$STAGE/Applications"
mkdir "$STAGE/.background"
cp Design/DMGBackground.tiff "$STAGE/.background/background.tiff"

# Lay out the window in a writable image, then compress it. Icon positions and
# window size must match Design/DMGBackground.svg.
VOL=Hush
[ -d "/Volumes/$VOL" ] && { echo "/Volumes/$VOL is already mounted; eject it first." >&2; exit 1; }
RW=$OUT/rw.dmg
hdiutil create -quiet -volname "$VOL" -srcfolder "$STAGE" -fs HFS+ -format UDRW "$RW"
hdiutil attach -quiet -noautoopen "$RW"
osascript <<APPLESCRIPT
tell application "Finder"
  tell disk "$VOL"
    open
    set current view of container window to icon view
    set toolbar visible of container window to false
    set statusbar visible of container window to false
    set pathbar visible of container window to false
    -- 640x420 content plus the 28 pt title bar.
    set bounds of container window to {200, 120, 840, 568}
    set opts to icon view options of container window
    set arrangement of opts to not arranged
    set icon size of opts to 128
    set text size of opts to 13
    set background picture of opts to file ".background:background.tiff"
    set position of item "Hush.app" of container window to {180, 214}
    set position of item "Applications" of container window to {460, 214}
    update without registering applications
    delay 1
    close
  end tell
end tell
APPLESCRIPT
sync
hdiutil detach -quiet "/Volumes/$VOL"
hdiutil convert -quiet "$RW" -format UDZO -imagekey zlib-level=9 -o "$OUT/$DMG"
rm -f "$RW"
hdiutil verify -quiet "$OUT/$DMG"

# Checksum file uses the bare file name, so `shasum -c` works next to the download.
(cd "$OUT" && shasum -a 256 "$DMG" > "$DMG.sha256")

echo
echo "Architectures: $ARCHS_BUILT"
echo "Signature:     ad-hoc, NOT notarized"
echo "DMG:           $OUT/$DMG"
echo "SHA-256:       $(cut -d' ' -f1 "$OUT/$DMG.sha256")"
