#!/bin/bash
# Build the site for blakeshao.xyz/jugglemaster3000 and deploy it to the Vercel
# project "kendama". The personal site rewrites /jugglemaster3000/* to it.
# Usage: ./Scripts/deploy-site.sh   (after UNIVERSAL=1 ./Scripts/build-app.sh)
set -euo pipefail
cd "$(dirname "$0")/.."
base="${KENDAMA_SITE_URL:-https://blakeshao.xyz/jugglemaster3000}"

if ! lipo -archs build/Kendama.app/Contents/MacOS/Kendama 2>/dev/null | grep -q x86_64; then
  echo "Run UNIVERSAL=1 ./Scripts/build-app.sh first." >&2
  exit 1
fi

rm -rf build/site
./Scripts/build-site.sh "$base"
vercel deploy build/site --prod --yes --project kendama --create-if-missing
