#!/bin/zsh
# Packages build/Stash.app into dist/Stash-<version>.dmg and .zip for sharing.
# Optional notarization (needs an Apple Developer account and a Developer ID-signed build):
#   NOTARY_PROFILE=<keychain profile from `xcrun notarytool store-credentials`> scripts/package.sh
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION=$(cat VERSION)
APP="build/Stash.app"
[[ -d "$APP" ]] || { echo "Run ./build.sh first"; exit 1; }
rm -rf dist && mkdir -p dist/dmg

# DMG with an Applications shortcut so people can drag Stash in.
cp -R "$APP" dist/dmg/
ln -s /Applications dist/dmg/Applications
hdiutil create -quiet -volname "Stash" -srcfolder dist/dmg -ov -format UDZO "dist/Stash-$VERSION.dmg"
rm -rf dist/dmg

if [[ -n "${NOTARY_PROFILE:-}" ]]; then
  [[ -n "${SIGN_IDENTITY:-}" ]] && codesign --force --timestamp --sign "$SIGN_IDENTITY" "dist/Stash-$VERSION.dmg"
  xcrun notarytool submit "dist/Stash-$VERSION.dmg" --keychain-profile "$NOTARY_PROFILE" --wait
  xcrun stapler staple "dist/Stash-$VERSION.dmg"
  xcrun stapler staple "$APP"
fi

ditto -c -k --keepParent "$APP" "dist/Stash-$VERSION.zip"
(cd dist && shasum -a 256 Stash-* > SHA256SUMS.txt)
ls -lh dist
