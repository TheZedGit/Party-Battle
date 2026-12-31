#!/bin/sh
set -eu
root="$SRCROOT/.."
sdk=$(xcrun --sdk "$PLATFORM_NAME" --show-sdk-path)
dest="$TARGET_BUILD_DIR/$UNLOCALIZED_RESOURCES_FOLDER_PATH"
model=ggml-small-q5_1.bin
test "$(shasum -a 256 "$root/.whisper/assets/$model" | cut -d' ' -f1)" = ae85e4a935d7a567bd102fe55afc16bb595bdb618e11b2fc7591bc08120411bb
mkdir -p "$dest"
cp "$root/.whisper/assets/$model" "$dest/$model"
export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"
set --
for arch in $ARCHS; do
    out="$PROJECT_TEMP_DIR/whisper-$PLATFORM_NAME-$arch"
    cmake -S "$root/native" -B "$out" -G "Unix Makefiles" \
      -DCMAKE_SYSTEM_NAME=iOS -DCMAKE_OSX_SYSROOT="$sdk" \
      -DCMAKE_OSX_ARCHITECTURES="$arch" -DCMAKE_BUILD_TYPE=Release \
      -DCMAKE_OSX_DEPLOYMENT_TARGET="$IPHONEOS_DEPLOYMENT_TARGET"
    cmake --build "$out" --target party_whisper --parallel 3
    test -s "$out/archives/libwhisper.a"
    xcrun libtool -static -o "$out/combined.a" "$out"/archives/*.a
    set -- "$@" "$out/combined.a"
done
xcrun lipo -create "$@" -output "$BUILT_PRODUCTS_DIR/libparty_whisper.a"
