#!/usr/bin/env bash
set -euo pipefail

# Downloads the official standalone `pi` binary from earendil-works/pi GitHub Releases
# into assets/bin/macos/pi so Xcode can bundle it into DontChat.app/Contents/Resources/bin/pi.
#
# Usage:
#   ./scripts/fetch_pi_binary.sh           # fetches latest release for current arch
#   ./scripts/fetch_pi_binary.sh v1.8.0    # fetches a specific release tag

VERSION="${1:-latest}"
ARCH="$(uname -m)"

case "$ARCH" in
  arm64) TARGET="pi-darwin-arm64.tar.gz" ;;
  x86_64) TARGET="pi-darwin-x64.tar.gz" ;;
  *)
    echo "Unsupported macOS architecture: $ARCH" >&2
    exit 1
    ;;
esac

OUT_DIR="$(cd "$(dirname "$0")/.." && pwd)/assets/bin/macos"
mkdir -p "$OUT_DIR"

if [ "$VERSION" = "latest" ]; then
  URL="https://github.com/earendil-works/pi/releases/latest/download/${TARGET}"
else
  URL="https://github.com/earendil-works/pi/releases/download/${VERSION}/${TARGET}"
fi

TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

echo "Downloading ${URL}..."
curl -fL "$URL" -o "${TMP_DIR}/${TARGET}"

echo "Extracting to ${OUT_DIR}..."
tar -xzf "${TMP_DIR}/${TARGET}" -C "$TMP_DIR"

PI_BIN="$(find "$TMP_DIR" -type f -name 'pi' | head -n 1)"
if [ -z "$PI_BIN" ]; then
  echo "Failed to locate 'pi' binary inside archive." >&2
  exit 1
fi

cp "$PI_BIN" "${OUT_DIR}/pi"
chmod +x "${OUT_DIR}/pi"

echo "Done! Bundled pi binary ready at: ${OUT_DIR}/pi"
"${OUT_DIR}/pi" --version
