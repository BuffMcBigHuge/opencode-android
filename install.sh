#!/data/data/com.termux/files/usr/bin/bash
# install.sh — fetch the ocphone toolchain into Termux's PATH.
#
#   curl -fsSL https://raw.githubusercontent.com/BuffMcBigHuge/opencode-android/main/install.sh | bash
#
# or, to read it first:
#   curl -fsSLO .../install.sh && less install.sh && bash install.sh
set -euo pipefail

REPO="${OCPHONE_REPO:-BuffMcBigHuge/opencode-android}"
BRANCH="${OCPHONE_BRANCH:-main}"
BASE="https://raw.githubusercontent.com/$REPO/$BRANCH"

if [ -z "${PREFIX:-}" ] || [ ! -d "$PREFIX" ]; then
  echo "This must run inside Termux." >&2
  exit 1
fi

echo "  fetching ocphone from $REPO@$BRANCH"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

fetch() {
  local src="$1" dst="$2"
  curl -fsSL "$BASE/$src" -o "$tmp/$dst"
  install -m 700 "$tmp/$dst" "$PREFIX/bin/$dst"
  echo "  ok  $PREFIX/bin/$dst"
}

fetch bin/ocphone       ocphone
fetch bin/doctor        ocphone-doctor
fetch bin/repair-termux ocphone-repair
fetch bin/rish-setup    ocphone-rish

echo
echo "  next:  ocphone install"
echo "  check: ocphone-doctor"
