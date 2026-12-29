#!/bin/bash
# Installs (or updates) Kendama from the latest GitHub release:
#
#   curl -fsSL https://raw.githubusercontent.com/blakeshao/jugglemaster3000/main/install.sh | bash
#
# Kendama isn't notarized yet. A zip downloaded with a browser would show
# "Apple could not verify…"; a zip fetched with curl doesn't carry the
# quarantine flag, so the app opens without that prompt.
set -euo pipefail

# Everything runs inside main so a truncated download can't run half a script.
main() {
  local repo="blakeshao/jugglemaster3000"
  local url="https://github.com/$repo/releases/latest/download/Kendama.zip"

  if [[ "$(uname -s)" != Darwin ]]; then
    fail "Kendama is a macOS app."
  fi
  local major
  major="$(sw_vers -productVersion | cut -d. -f1)"
  if (( major < 14 )); then
    fail "Kendama needs macOS 14 (Sonoma) or later; this Mac has $(sw_vers -productVersion)."
  fi

  local dest="/Applications"
  if [[ ! -w "$dest" ]]; then
    dest="$HOME/Applications"
    mkdir -p "$dest"
  fi

  # Global, not local: the EXIT trap runs after main has returned.
  tmp="$(mktemp -d)"
  trap 'rm -rf "$tmp"' EXIT

  echo "Downloading Kendama…"
  curl -fL --progress-bar "$url" -o "$tmp/Kendama.zip" \
    || fail "Download failed from $url"
  ditto -x -k "$tmp/Kendama.zip" "$tmp" || fail "The download is not a valid zip."
  [[ -d "$tmp/Kendama.app" ]] || fail "The zip doesn't contain Kendama.app."

  # Quit a running copy before replacing it.
  if pgrep -xq Kendama; then
    echo "Quitting the running Kendama…"
    pkill -x Kendama || true
    sleep 1
  fi

  rm -rf "$dest/Kendama.app"
  mv "$tmp/Kendama.app" "$dest/"
  xattr -dr com.apple.quarantine "$dest/Kendama.app" 2>/dev/null || true

  echo "Installed to $dest/Kendama.app"
  open "$dest/Kendama.app"
  echo "Look for the small kendama in the menu bar. That's also where Quit is."
}

fail() {
  echo "error: $*" >&2
  exit 1
}

main "$@"
