#!/usr/bin/env bash
set -euo pipefail

# LensPrompt Release DMG Builder
#
# Usage:
#   ./scripts/build_dmg.sh
#
# Optional environment variables (requires a paid Apple Developer account):
#   SIGNING_IDENTITY="Developer ID Application: Your Name (TEAMID)"
#   NOTARY_PROFILE="LensPromptNotary"   # keychain profile created with `xcrun notarytool store-credentials`

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"

APP_NAME="LensPrompt"
SCHEME="LensPrompt"
BUILD_DIR="$ROOT_DIR/build"
DERIVED_DATA="$BUILD_DIR/DerivedData"
STAGING_DIR="$BUILD_DIR/dmg-staging"
DIST_DIR="$ROOT_DIR/dist"

echo "==> Generating Xcode project with XcodeGen..."
xcodegen generate

echo "==> Building Release app..."
rm -rf "$STAGING_DIR"
mkdir -p "$STAGING_DIR" "$DIST_DIR"

XCODEBUILD_ARGS=(
  -scheme "$SCHEME"
  -configuration Release
  -destination "platform=macOS"
  -derivedDataPath "$DERIVED_DATA"
  clean build
)

if [[ -n "${SIGNING_IDENTITY:-}" ]]; then
  echo "==> Signing Release build with: $SIGNING_IDENTITY"
  XCODEBUILD_ARGS+=(
    "CODE_SIGN_STYLE=Manual"
    "CODE_SIGN_IDENTITY=$SIGNING_IDENTITY"
    "OTHER_CODE_SIGN_FLAGS=--timestamp"
  )
else
  echo "==> No SIGNING_IDENTITY set; using local ad-hoc signing (for personal testing only)."
  XCODEBUILD_ARGS+=(
    "CODE_SIGN_IDENTITY=-"
    "CODE_SIGNING_REQUIRED=NO"
  )
fi

xcodebuild "${XCODEBUILD_ARGS[@]}"

APP_PATH="$DERIVED_DATA/Build/Products/Release/$APP_NAME.app"
if [[ ! -d "$APP_PATH" ]]; then
  echo "Error: Built app not found at $APP_PATH" >&2
  exit 1
fi

VERSION=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$APP_PATH/Contents/Info.plist")
BUILD_NUMBER=$(/usr/libexec/PlistBuddy -c "Print :CFBundleVersion" "$APP_PATH/Contents/Info.plist")
DMG_NAME="$APP_NAME-$VERSION.dmg"
DMG_PATH="$DIST_DIR/$DMG_NAME"

echo "==> Packaging $APP_NAME $VERSION ($BUILD_NUMBER) into DMG..."
cp -R "$APP_PATH" "$STAGING_DIR/"
ln -s /Applications "$STAGING_DIR/Applications"

rm -f "$DMG_PATH"
hdiutil create \
  -volname "$APP_NAME $VERSION" \
  -srcfolder "$STAGING_DIR" \
  -ov \
  -format UDZO \
  "$DMG_PATH"

if [[ -n "${SIGNING_IDENTITY:-}" ]]; then
  echo "==> Signing DMG with: $SIGNING_IDENTITY"
  codesign --force --sign "$SIGNING_IDENTITY" --timestamp "$DMG_PATH"
fi

if [[ -n "${NOTARY_PROFILE:-}" ]]; then
  if [[ -z "${SIGNING_IDENTITY:-}" ]]; then
    echo "Error: NOTARY_PROFILE requires SIGNING_IDENTITY to be set." >&2
    exit 1
  fi
  echo "==> Submitting DMG for Apple notarisation..."
  xcrun notarytool submit "$DMG_PATH" --keychain-profile "$NOTARY_PROFILE" --wait
  echo "==> Stapling notarisation ticket to DMG..."
  xcrun stapler staple "$DMG_PATH"
  xcrun stapler validate "$DMG_PATH"
else
  echo "==> Skipping notarisation (set SIGNING_IDENTITY and NOTARY_PROFILE to sign & notarise)."
fi

rm -rf "$STAGING_DIR"

DMG_SIZE=$(du -sh "$DMG_PATH" | awk '{print $1}')
echo ""
echo "Done! Created: $DMG_PATH ($DMG_SIZE)"
