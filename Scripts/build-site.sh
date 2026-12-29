#!/bin/bash
# Package the static site for a preview or for its public HTTPS address.
# Usage: ./Scripts/build-site.sh [base-url] [path/to/Kendama.app]
set -euo pipefail
cd "$(dirname "$0")/.."
base="${1:-http://localhost:4173}"
base="${base%/}"
app="${2:-build/Kendama.app}"
out=build/site

# The URL is embedded in both HTML and a shell command.
if ! [[ "$base" =~ ^(https://[a-zA-Z0-9.-]+|http://(127\.0\.0\.1|localhost))(:[0-9]+)?(/[a-zA-Z0-9._/-]+)?$ ]]; then
  echo "Supply an HTTPS site URL or a local preview URL." >&2
  exit 1
fi
if [[ ! -x "$app/Contents/MacOS/Kendama" ]]; then
  echo "Run UNIVERSAL=1 ./Scripts/build-app.sh first." >&2
  exit 1
fi

mkdir -p "$out"
cp Website/* "$out/"
# Use the existing installer with the site as its download source.
sed "s|http://localhost:4173/|$base/|g" Website/index.html > "$out/index.html"
sed -e "s|from the latest GitHub release|from $base|" \
    -e "s|https://raw.githubusercontent.com/blakeshao/dama-ken/main/|$base/|g" \
    -e '/^  local repo=/d' \
    -e "s|^  local url=.*|  local url=\"$base/Kendama.zip\"|" install.sh > "$out/install.sh"
grep -Fq "$base/" "$out/index.html"
grep -Fq "$base/Kendama.zip" "$out/install.sh"
bash -n "$out/install.sh"
ditto -c -k --sequesterRsrc --keepParent "$app" "$out/Kendama.zip"
echo "Ready to serve $out/ at $base/"
