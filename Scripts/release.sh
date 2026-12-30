#!/bin/bash
# Builds a universal JuggleMaster3000.app and zips it for a GitHub release.
#
#   ./Scripts/release.sh 1.0          → build/JuggleMaster3000.zip
#   gh release create v1.0 build/JuggleMaster3000.zip --title "JuggleMaster3000 1.0" --generate-notes
#
# install.sh always downloads the zip attached to the latest release, so the
# asset must keep the name JuggleMaster3000.zip.
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION="${1:?usage: Scripts/release.sh <version>, e.g. 1.0}"

if [[ -n "$(git status --porcelain)" ]]; then
  echo "warning: the working tree has uncommitted changes; they will be in this build" >&2
fi

KENDAMA_VERSION="$VERSION" \
KENDAMA_BUILD="$(git rev-list --count HEAD)" \
UNIVERSAL=1 \
  ./Scripts/build-app.sh

ZIP="build/JuggleMaster3000.zip"
rm -f "$ZIP"
ditto -c -k --sequesterRsrc --keepParent build/JuggleMaster3000.app "$ZIP"

echo
lipo -archs build/JuggleMaster3000.app/Contents/MacOS/JuggleMaster3000 | sed 's/^/Architectures: /'
du -h "$ZIP" | cut -f1 | sed 's/^/Size: /'
shasum -a 256 "$ZIP" | cut -d' ' -f1 | sed 's/^/SHA-256: /'
echo
echo "Publish with:"
echo "  gh release create v$VERSION $ZIP --title \"JuggleMaster3000 $VERSION\" --generate-notes"
