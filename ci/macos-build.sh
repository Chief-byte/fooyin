#!/bin/bash

set -euo pipefail

export FOOYIN_DIR=$PWD
export SDKROOT=$(xcrun --sdk macosx --show-sdk-path)
export CC=$(brew --prefix llvm)/bin/clang
export CXX=$(brew --prefix llvm)/bin/clang++
export CXXFLAGS="-fexperimental-library"
export PATH="$(brew --prefix bison)/bin:$(brew --prefix flex)/bin:$PATH"
export CMAKE_PREFIX_PATH="$(brew --prefix qt);$(brew --prefix icu4c@78);$(brew --prefix libcdio);$(brew --prefix libcdio-paranoia)"
export PKG_CONFIG_PATH="$(brew --prefix libarchive)/lib/pkgconfig:$(brew --prefix libcdio)/lib/pkgconfig:$(brew --prefix libcdio-paranoia)/lib/pkgconfig:${PKG_CONFIG_PATH:-}"
BUILD_CCACHE="${BUILD_CCACHE:-ON}"
BUILD_PCH="${BUILD_PCH:-OFF}"
# Set CREATE_DMG=0 on headless CI machines where CPack's DragNDrop generator
# cannot drive Finder via AppleScript; it then produces a portable zip only.
CREATE_DMG="${CREATE_DMG:-1}"

cmake -S "$FOOYIN_DIR" \
  -G Ninja \
  -B build \
  -DCMAKE_BUILD_TYPE=Release \
  -DCMAKE_OSX_DEPLOYMENT_TARGET=14.0 \
  -DCMAKE_OSX_SYSROOT="$SDKROOT" \
  -DICU_ROOT="$(brew --prefix icu4c@78)" \
  -DFETCH_PROJECTM=ON \
  -DENABLE_SYSTEM_GLM=ON \
  -DBUILD_CCACHE="$BUILD_CCACHE" \
  -DBUILD_PCH="$BUILD_PCH"

cmake --build build
if [ "$BUILD_CCACHE" = "ON" ]; then
  ccache --show-stats || true
fi
cd build
if [ "$CREATE_DMG" = "1" ]; then
  cpack -G DragNDrop

  mkdir -p ../dmg
  mv ./*.dmg ../dmg

  # Verify the packaged app is fully self-contained, then also provide a zip
  # containing only fooyin.app for easy local testing.
  DMG_FILE=$(find ../dmg -maxdepth 1 -name '*.dmg' -print -quit)
  MOUNT_DIR=$(mktemp -d "${TMPDIR:-/tmp}/fooyin-dmg.XXXXXX")
  cleanup() {
    hdiutil detach "${MOUNT_DIR}" -quiet || true
    rmdir "${MOUNT_DIR}" 2>/dev/null || true
  }
  trap cleanup EXIT
  hdiutil attach "${DMG_FILE}" -nobrowse -readonly -noverify -mountpoint "${MOUNT_DIR}"
  "${FOOYIN_DIR}/ci/macos-verify-portable.sh" "${MOUNT_DIR}/fooyin.app"
  ditto -c -k --sequesterRsrc --keepParent "${MOUNT_DIR}/fooyin.app" "../dmg/fooyin-macos-portable.zip"
else
  cd ..
  STAGE_DIR="${FOOYIN_DIR}/stage"
  rm -rf "${STAGE_DIR}"
  mkdir -p dmg
  cmake --install build --prefix "${STAGE_DIR}"
  "${FOOYIN_DIR}/ci/macos-verify-portable.sh" "${STAGE_DIR}/fooyin.app"
  ditto -c -k --sequesterRsrc --keepParent "${STAGE_DIR}/fooyin.app" "dmg/fooyin-macos-portable.zip"
fi
