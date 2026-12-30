#!/bin/bash
# Installs (or updates) JuggleMaster3000 from the latest GitHub release:
#
#   curl -fsSL https://raw.githubusercontent.com/blakeshao/jugglemaster3000/main/install.sh | bash
#
# JuggleMaster3000 isn't notarized yet. A zip downloaded with a browser would show
# "Apple could not verify…"; a zip fetched with curl doesn't carry the
# quarantine flag, so the app opens without that prompt.
set -euo pipefail

# Everything runs inside main so a truncated download can't run half a script.
main() {
  local repo="blakeshao/jugglemaster3000"
  local url="https://github.com/$repo/releases/latest/download/JuggleMaster3000.zip"

  if [[ "$(uname -s)" != Darwin ]]; then
    fail "JuggleMaster3000 is a macOS app."
  fi
  local major
  major="$(sw_vers -productVersion | cut -d. -f1)"
  if (( major < 14 )); then
    fail "JuggleMaster3000 needs macOS 14 (Sonoma) or later; this Mac has $(sw_vers -productVersion)."
  fi

  local dest="/Applications"
  if [[ ! -w "$dest" ]]; then
    dest="$HOME/Applications"
    mkdir -p "$dest"
  fi

  # Global, not local: the EXIT trap runs after main has returned.
  tmp="$(mktemp -d)"
  trap 'rm -rf "$tmp"' EXIT

  echo "Downloading JuggleMaster3000…"
  curl -fL --progress-bar "$url" -o "$tmp/JuggleMaster3000.zip" \
    || fail "Download failed from $url"
  ditto -x -k "$tmp/JuggleMaster3000.zip" "$tmp" || fail "The download is not a valid zip."
  [[ -d "$tmp/JuggleMaster3000.app" ]] || fail "The zip doesn't contain JuggleMaster3000.app."

  # Quit a running copy before replacing it. Kendama is the app's old name.
  local name
  for name in JuggleMaster3000 Kendama; do
    if pgrep -xq "$name"; then
      echo "Quitting the running $name…"
      pkill -x "$name" || true
      sleep 1
    fi
  done

  rm -rf "$dest/JuggleMaster3000.app" "$dest/Kendama.app"
  mv "$tmp/JuggleMaster3000.app" "$dest/"
  xattr -dr com.apple.quarantine "$dest/JuggleMaster3000.app" 2>/dev/null || true

  echo "Installed to $dest/JuggleMaster3000.app"
  open "$dest/JuggleMaster3000.app"
  echo "Look for the small kendama in the menu bar. That's also where Quit is."
}

fail() {
  echo "error: $*" >&2
  exit 1
}

main "$@"
