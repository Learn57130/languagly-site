#!/bin/sh
# Languagly (private beta) — one-line macOS installer
#
#   curl -fsSL https://learn57130.github.io/languagly-site/install.sh | sh
#
# Dry-run (preflight + download + SHA-256 verification only, no install):
#   curl -fsSL https://learn57130.github.io/languagly-site/install.sh | sh -s -- --check
#
# Source / guide: https://learn57130.github.io/languagly-site/install.html
set -eu

VERSION="2.40.0"
ZIP_URL="https://github.com/Learn57130/languagly-updates/releases/download/v${VERSION}/Languagly-${VERSION}.zip"
EXPECTED_SHA256="e8f2cba0f93d63ed920ccc99cb177519194dad8df86dab9b058b34338ec67400"
APP_DST="/Applications/Languagly.app"
DRY_RUN="${LANGUAGLY_DRY_RUN:-0}"

for arg in "$@"; do
  case "$arg" in
    --check) DRY_RUN="1" ;;
    *)
      printf 'Unknown option: %s\n' "$arg" >&2
      printf 'Usage: install.sh [--check]\n' >&2
      exit 64
      ;;
  esac
done

say()  { printf '\033[1;34m==>\033[0m %s\n' "$1"; }
fail() { printf '\033[1;31mError:\033[0m %s\n' "$1" >&2; exit 1; }

# 1. Platform checks
[ "$(uname -s)" = "Darwin" ] || fail "Languagly is a macOS app."
ARCH="$(uname -m)"
[ "$ARCH" = "arm64" ] || fail "Languagly requires Apple Silicon (M1 or newer). Intel Macs ($ARCH) are not supported."

MACOS_VER="$(sw_vers -productVersion)"
MACOS_MAJOR="$(printf '%s' "$MACOS_VER" | cut -d. -f1)"
if [ "$MACOS_MAJOR" -lt 15 ]; then
  fail "Languagly requires macOS 15 Sequoia or newer (found macOS $MACOS_VER)."
fi

say "Installing Languagly ${VERSION} (beta) — Apple Silicon, macOS ${MACOS_VER}"

# 2. Download & verify SHA-256
TMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/languagly-install.XXXXXX")"
trap 'rm -rf "$TMP_DIR"' EXIT INT TERM

ZIP_PATH="$TMP_DIR/Languagly-${VERSION}.zip"
say "Downloading Languagly-${VERSION}.zip (~20 MB)..."
curl -fL --progress-bar "$ZIP_URL" -o "$ZIP_PATH"

say "Verifying SHA-256 checksum..."
ACTUAL_SHA256="$(shasum -a 256 "$ZIP_PATH" | awk '{print $1}')"
if [ "$ACTUAL_SHA256" != "$EXPECTED_SHA256" ]; then
  fail "Checksum mismatch!\n  Expected: $EXPECTED_SHA256\n  Actual:   $ACTUAL_SHA256"
fi

if [ "$DRY_RUN" = "1" ]; then
  say "Check passed: Apple Silicon, macOS ${MACOS_VER}, archive SHA-256 verified."
  exit 0
fi

# 3. Extract
EXTRACT_DIR="$TMP_DIR/extracted"
mkdir -p "$EXTRACT_DIR"
say "Extracting archive..."
ditto -x -k "$ZIP_PATH" "$EXTRACT_DIR"
APP_SRC="$EXTRACT_DIR/Languagly.app"
[ -d "$APP_SRC" ] || fail "Archive did not contain Languagly.app."

# 4. Quit any running instance cleanly before replacing
if pgrep -x Languagly >/dev/null 2>&1; then
  say "Closing running Languagly..."
  osascript -e 'tell application "Languagly" to quit' >/dev/null 2>&1 || true
  i=0
  while pgrep -x Languagly >/dev/null 2>&1 && [ "$i" -lt 10 ]; do
    sleep 0.2
    i=$((i + 1))
  done
  pkill -x Languagly >/dev/null 2>&1 || true
fi

# 5. Replace /Applications/Languagly.app atomically
say "Installing to ${APP_DST}..."
if [ -w "/Applications" ]; then
  if [ -e "$APP_DST" ]; then
    mv "$APP_DST" "$TMP_DIR/old-Languagly.app"
  fi
  mv "$APP_SRC" "$APP_DST"
  xattr -dr com.apple.quarantine "$APP_DST" 2>/dev/null || true
else
  say "Administrator password required to write to /Applications:"
  sudo sh -c '
    set -eu
    dst="$1"; src="$2"; old="$3"
    [ -e "$dst" ] && mv "$dst" "$old"
    mv "$src" "$dst"
    xattr -dr com.apple.quarantine "$dst" 2>/dev/null || true
  ' sh "$APP_DST" "$APP_SRC" "$TMP_DIR/old-Languagly.app"
fi

# 6. Launch
say "Launching Languagly..."
open "$APP_DST"

cat <<'EOF'

Done! What to do next:
  1. Look for the cloud icon in the top-right menu bar (no Dock icon).
  2. Allow Accessibility (System Settings -> Privacy & Security -> Accessibility)
     so Cmd+T, Cmd+G, and Apply correction / Replace selection work anywhere.
  3. On first launch, Apple's language pack and Buddy 1.0 (2.05 GB) download once.

Guide & troubleshooting: https://learn57130.github.io/languagly-site/install.html
EOF
