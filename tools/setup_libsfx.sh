#!/usr/bin/env bash
# Fetch and build the libSFX toolchain (ca65/ld65 + SuperFamicheck) into ./libSFX.
# Pinned so builds are reproducible. Safe to re-run: skips work that is done.
set -euo pipefail
LIBSFX_REPO="https://github.com/Optiroc/libSFX.git"
LIBSFX_COMMIT="61b3ea97e398333c1b7a6f62a53f1112fdfb6070"

cd "$(dirname "$0")/.."
if [ ! -d libSFX/.git ]; then
  git clone "$LIBSFX_REPO" libSFX
fi
git -C libSFX fetch --quiet origin "$LIBSFX_COMMIT" || true
git -C libSFX checkout --quiet "$LIBSFX_COMMIT"
git -C libSFX submodule update --init --recursive --depth 1

if [ ! -x libSFX/tools/cc65/bin/ca65 ] || [ ! -x libSFX/tools/superfamicheck/build/release/superfamicheck ]; then
  make -C libSFX cc65 superfamicheck
fi
echo "libSFX ready at $(git -C libSFX rev-parse --short HEAD)"
