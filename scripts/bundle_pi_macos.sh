#!/usr/bin/env bash
set -euo pipefail

# Bundles assets/bin/macos/pi into DontChat.app/Contents/Resources/bin/pi
# during the Xcode Runner build phase.

PI_SRC="${PROJECT_DIR}/../assets/bin/macos/pi"
PI_DST_DIR="${BUILT_PRODUCTS_DIR}/${CONTENTS_FOLDER_PATH}/Resources/bin"
PI_DST="${PI_DST_DIR}/pi"

if [ ! -f "$PI_SRC" ]; then
  echo "warning: Bundled pi binary not found at ${PI_SRC}. Run ./scripts/fetch_pi_binary.sh to include pi in the app bundle."
  exit 0
fi

mkdir -p "$PI_DST_DIR"
cp -f "$PI_SRC" "$PI_DST"
chmod +x "$PI_DST"

if [ -n "${EXPANDED_CODE_SIGN_IDENTITY:-}" ] && [ "${EXPANDED_CODE_SIGN_IDENTITY}" != "-" ]; then
  codesign --force --sign "${EXPANDED_CODE_SIGN_IDENTITY}" --options runtime --timestamp=none "$PI_DST" || true
fi

echo "Bundled pi sidecar -> ${PI_DST}"
