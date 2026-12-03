#!/usr/bin/env bash
set -euo pipefail

echo "=== 1. Checking Out bmdhacks/armsx2-turnip (branch: malisx2) ==="
MESA_COMMIT=$(grep -hoE '[0-9a-f]{40}' meson.build | head -n 1)
HOST="github.com"
REPO="bmdhacks/armsx2-turnip.git"
MESA_URL="https://${HOST}/${REPO}"

mkdir -p mesa
git -C mesa init
git -C mesa remote add origin "$MESA_URL"
if ! git -C mesa fetch --depth 1 origin "$MESA_COMMIT"; then
  git -C mesa fetch --filter=blob:none origin malisx2
fi
git -C mesa checkout "$MESA_COMMIT"

echo "=== 2. Patching Android NDK Path & Bindgen Clang Resource Dir ==="
ACTUAL_NDK="${ANDROID_NDK_HOME:-$1}"
TOOLCHAIN="$ACTUAL_NDK/toolchains/llvm/prebuilt/linux-x86_64"
CLANG_RES=$("$TOOLCHAIN/bin/aarch64-linux-android29-clang" -print-resource-dir)
SYS_LIBCLANG=$(dirname "$(find /usr/lib -name "libclang-*.so*" | head -n 1)")

echo "Using NDK: $ACTUAL_NDK"
echo "Clang Resource Dir: $CLANG_RES"
echo "System libclang Dir: $SYS_LIBCLANG"

sed -i "s|^ndk = .*|ndk = '$ACTUAL_NDK'|g" cross/android-aarch64.ini
sed -i "s|'-D__ANDROID_API__=' + api\]|'-D__ANDROID_API__=' + api, '-resource-dir=$CLANG_RES']|g" cross/android-aarch64.ini

export LIBCLANG_PATH="$SYS_LIBCLANG"

echo "=== 3. Configuring Meson (Gaming Stable Release + LTO) ==="
meson setup build-android \
  --cross-file cross/android-aarch64.ini \
  -Dbuildtype=release \
  -Db_ndebug=true \
  -Db_lto=true

echo "=== 4. Compiling with Ninja ==="
if ! ninja -C build-android; then
  echo "=== Build failed, re-running single-threaded (-j1) to show exact error ==="
  ninja -C build-android -j1
fi

echo "=== 5. Stripping Binary & Creating Adrenotools Zip ==="
NDK_BIN="$TOOLCHAIN/bin"
mkdir -p package
"$NDK_BIN/llvm-strip" --strip-unneeded -o package/libvulkan_malisx2.so build-android/src/libvulkan_malisx2.so

cat << 'EOF' > package/meta.json
{
  "schemaVersion": 1,
  "name": "MaliSX2 Gaming Stable",
  "description": "Game-optimized MaliSX2 Vulkan driver (Release + LTO + NDEBUG)",
  "author": "actagz2134-blip",
  "packageVersion": "1",
  "vendor": "Arm",
  "driverVersion": "0.6.1-game",
  "minApi": 29,
  "libraryName": "libvulkan_malisx2.so"
}
EOF

cd package
zip -r ../malisx2-gaming-stable.zip libvulkan_malisx2.so meta.json
echo "=== DONE! ==="
