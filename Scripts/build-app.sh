#!/bin/bash
# Builds Kendama.app into ./build (no Xcode needed, only the Swift toolchain).
set -euo pipefail
cd "$(dirname "$0")/.."

swift build -c release --product Kendama
BIN="$(swift build -c release --show-bin-path)/Kendama"

APP="build/Kendama.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/Kendama"
cp -R "Sources/Kendama/Artwork" "$APP/Contents/Resources/"

# App icon, rendered by the app itself from the same meshes it draws on screen.
ICONSET="build/Kendama.iconset"
rm -rf "$ICONSET"
mkdir -p "$ICONSET"
"$BIN" --render-icon build/icon-1024.png
for size in 16 32 128 256 512; do
  sips -z $size $size build/icon-1024.png --out "$ICONSET/icon_${size}x${size}.png" >/dev/null
  sips -z $((size * 2)) $((size * 2)) build/icon-1024.png --out "$ICONSET/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/Kendama.icns"
rm -rf "$ICONSET"

cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>Kendama</string>
  <key>CFBundleDisplayName</key><string>Kendama</string>
  <key>CFBundleIdentifier</key><string>local.kendama.charm</string>
  <key>CFBundleExecutable</key><string>Kendama</string>
  <key>CFBundleIconFile</key><string>Kendama</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSUIElement</key><true/>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSSupportsAutomaticGraphicsSwitching</key><true/>
</dict>
</plist>
PLIST

codesign --force --sign - "$APP" >/dev/null 2>&1 || true
echo "Built $APP"
