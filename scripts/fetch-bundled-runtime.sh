#!/bin/bash
# Downloads the pinned Wine and DXVK archives and verifies their SHA-256 checksums.
# The build copies BundledRuntime/ into VESSEL.app/Contents/Resources/Runtime so the app
# needs nothing from the internet after installation.
# (The Wine archive is ~185 MB, above GitHub's 100 MB per-file limit, so it is fetched at build time.)
set -euo pipefail
cd "$(dirname "$0")/.."
DEST="${1:-BundledRuntime}"
mkdir -p "$DEST"

fetch() {
  local url="$1" sha="$2" name
  name="$(basename "$url")"
  if [ -f "$DEST/$name" ] && echo "$sha  $DEST/$name" | shasum -a 256 -c - >/dev/null 2>&1; then
    echo "✓ $name (cached)"; return
  fi
  echo "↓ $name"
  curl -fL --retry 4 --retry-delay 3 -o "$DEST/$name.part" "$url"
  echo "$sha  $DEST/$name.part" | shasum -a 256 -c -
  mv "$DEST/$name.part" "$DEST/$name"
}

# Keep in sync with RuntimeManifest.pinned and DXVKManifest.pinned (unit tests check this).
fetch "https://github.com/Gcenx/macOS_Wine_builds/releases/download/11.0_1/wine-stable-11.0_1-macos-x64.tar.xz" \
      "b50dc50ec7f41d58b115a6b685d4d1315ba3c797bd3aa0f49213f2703cb82388"
fetch "https://github.com/Gcenx/DXVK-macOS/releases/download/v1.10.3-20230507-repack/dxvk-macOS-async-v1.10.3-20230507-repack.tar.gz" \
      "acd1520ad105d8ef124a09c8e11a259a5dc8bdc565ad18e0e52693f9807b2477"
ls -lh "$DEST"
