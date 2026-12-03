#!/usr/bin/env bash
set -euo pipefail

echo "=== 1. Checking Out bmdhacks/armsx2-turnip (branch: malisx2) ==="
MESA_COMMIT=$(grep -hoE '[0-9a-f]{40}' meson.build | head -n 1)
HOST="github.com"
REPO="bmdhacks/armsx2-turnip.git"
MESA_URL="https://${HOST}/${REPO}"

echo "Mesa URL: $MESA_URL"
echo "Mesa Commit: $MESA_COMMIT"

mkdir -p mesa
git -C mesa init
git -C mesa remote add origin "$MESA_URL"
if ! git -C mesa fetch --depth 1 origin "$MESA_COMMIT"; then
  echo "Shallow fetch failed, fetching malisx2 branch..."
  git -C mesa fetch --filter=blob:none origin malisx2
fi
git -C mesa checkout "$MESA_COMMIT"

echo "=== 2. Patching Android NDK Path ==="
ACTUAL_NDK="${ANDROID_NDK_HOME:-$1}"
echo "Using NDK: $ACTUAL_NDK"
sed -i "s|^ndk = .*|ndk = '$ACTUAL_NDK'|g" cross/android-aarch64.ini

echo "=== 3. Configuring Meson (Gaming Stable) ==="
meson setup build-android \
  --cross-file cross/android-aarch64.ini \
  -Dbuildtype=release \
  -Db_ndebug=true \
  -Db_lto=true \
  -Dc_args="['-O3', '-fno-fast-math', '-fomit-frame-pointer', '-ffunction-sections', '-fdata-sections', '-Wno-error']" \
  -Dcpp_args="['-O3', '-fno-fast-math', '-fomit-frame-pointer', '-ffunction-sections', '-fdata-sections', '-Wno-error']" \
  -Dc_link_args="['-Wl,--gc-sections', '-Wl,-O1']" \
  -Dcpp_link_args="['-static-libstdc++', '-Wl,--gc-sections', '-Wl,-O1']"

echo "=== 4. Compiling with Ninja ==="
ninja -C build-android

echo "=== 5. Stripping Binary & Creating Adrenotools Zip ==="
NDK_BIN="$ACTUAL_NDK/toolchains/llvm/prebuilt/linux-x86_64/bin"
mkdir -p package
"$NDK_BIN/llvm-strip" --strip-unneeded -o package/libvulkan_malisx2.so build-android/src/libvulkan_malisx2.so

cat << 'EOF' > package/meta.json
{
  "schemaVersion": 1,
  "name": "MaliSX2 Gaming Stable",
  "description": "Game-optimized MaliSX2 Vulkan driver (O3 + LTO + Safe Math)",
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
