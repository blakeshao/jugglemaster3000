#!/bin/bash
# Builds JuggleMaster3000.app into ./build (no Xcode needed, only the Swift toolchain).
#
#   KENDAMA_VERSION=1.2  version shown in Finder (default 1.0)
#   KENDAMA_BUILD=42     build number (default 1)
#   UNIVERSAL=1          build for both Apple silicon and Intel Macs
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION="${KENDAMA_VERSION:-1.0}"
BUILD_NUMBER="${KENDAMA_BUILD:-1}"

swift build -c release --product Kendama
BIN="$(swift build -c release --show-bin-path)/Kendama"

NAME="JuggleMaster3000"
APP="build/$NAME.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
if [[ "${UNIVERSAL:-0}" == 1 ]]; then
  BINS=()
  for arch in arm64 x86_64; do
    triple="$arch-apple-macosx14.0"
    swift build -c release --product Kendama --triple "$triple"
    BINS+=("$(swift build -c release --triple "$triple" --show-bin-path)/Kendama")
  done
  lipo -create "${BINS[@]}" -output "$APP/Contents/MacOS/$NAME"
else
  cp "$BIN" "$APP/Contents/MacOS/$NAME"
fi
cp -R "Sources/Kendama/Artwork" "$APP/Contents/Resources/"

# App icon, rendered by the app itself from the same meshes it draws on screen.
ICONSET="build/$NAME.iconset"
rm -rf "$ICONSET"
mkdir -p "$ICONSET"
"$BIN" --render-icon build/icon-1024.png
for size in 16 32 128 256 512; do
  sips -z $size $size build/icon-1024.png --out "$ICONSET/icon_${size}x${size}.png" >/dev/null
  sips -z $((size * 2)) $((size * 2)) build/icon-1024.png --out "$ICONSET/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/$NAME.icns"
rm -rf "$ICONSET"

# The identifier predates the rename; keeping it keeps saved settings.
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>$NAME</string>
  <key>CFBundleDisplayName</key><string>$NAME</string>
  <key>CFBundleIdentifier</key><string>local.kendama.charm</string>
  <key>CFBundleExecutable</key><string>$NAME</string>
  <key>CFBundleIconFile</key><string>$NAME</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$BUILD_NUMBER</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSUIElement</key><true/>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSSupportsAutomaticGraphicsSwitching</key><true/>
</dict>
</plist>
PLIST

codesign --force --sign - "$APP" >/dev/null 2>&1 || true
echo "Built $APP"
