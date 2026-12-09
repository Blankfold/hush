#!/bin/bash
# Builds an early-access DMG: clean universal Release build, ad-hoc signature
# (no Apple Developer account, so NOT notarized), Applications shortcut, SHA-256.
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
hdiutil create -quiet -volname Hush -srcfolder "$STAGE" -fs HFS+ -format UDZO "$OUT/$DMG"
hdiutil verify -quiet "$OUT/$DMG"

# Checksum file uses the bare file name, so `shasum -c` works next to the download.
(cd "$OUT" && shasum -a 256 "$DMG" > "$DMG.sha256")

echo
echo "Architectures: $ARCHS_BUILT"
echo "Signature:     ad-hoc, NOT notarized"
echo "DMG:           $OUT/$DMG"
echo "SHA-256:       $(cut -d' ' -f1 "$OUT/$DMG.sha256")"
