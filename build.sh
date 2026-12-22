#!/bin/zsh
# Builds Stash.app (Apple Silicon + Intel) into build/.
#   ./build.sh            build only
#   ./build.sh --install  build, then install to ~/Applications and launch
#
# Signing: by default the app is ad-hoc signed (fine for your own Mac).
# To sign for distribution, set SIGN_IDENTITY to your "Developer ID Application: ..." identity.
set -euo pipefail
cd "$(dirname "$0")"

VERSION=$(cat VERSION)
BUILD_NUMBER=${BUILD_NUMBER:-$(git rev-list --count HEAD 2>/dev/null || echo 1)}
APP="build/Stash.app"
rm -rf "$APP" build/obj
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" build/obj

for arch in arm64 x86_64; do
  swiftc -O -swift-version 5 -target "$arch-apple-macos14" Sources/*.swift -o "build/obj/Stash-$arch"
done
lipo -create build/obj/Stash-arm64 build/obj/Stash-x86_64 -output "$APP/Contents/MacOS/Stash"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>Stash</string>
  <key>CFBundleDisplayName</key><string>Stash</string>
  <key>CFBundleIdentifier</key><string>app.stash.clipboard</string>
  <key>CFBundleExecutable</key><string>Stash</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$BUILD_NUMBER</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSUIElement</key><true/>
  <key>NSHumanReadableCopyright</key><string>MIT License</string>
</dict>
</plist>
PLIST

if [[ -n "${SIGN_IDENTITY:-}" ]]; then
  codesign --force --options runtime --timestamp --sign "$SIGN_IDENTITY" "$APP"
else
  codesign --force --sign - "$APP"
fi
echo "Built $APP ($VERSION, $(lipo -archs "$APP/Contents/MacOS/Stash"))"

if [[ "${1:-}" == "--install" ]]; then
  pkill -x Stash 2>/dev/null || true
  pkill -x ClipboardHistory 2>/dev/null || true   # the app's name before it was Stash
  rm -rf ~/Applications/Stash.app
  mkdir -p ~/Applications && cp -R "$APP" ~/Applications/
  open ~/Applications/Stash.app
  echo "Installed to ~/Applications/Stash.app"
fi
