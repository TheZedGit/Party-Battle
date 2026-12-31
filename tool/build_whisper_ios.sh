#!/bin/sh
set -eu
root="$SRCROOT/.."
sdk=$(xcrun --sdk "$PLATFORM_NAME" --show-sdk-path)
dest="$TARGET_BUILD_DIR/$UNLOCALIZED_RESOURCES_FOLDER_PATH"
mkdir -p "$dest"
copy_model() {
    model="$1"
    expected="$2"
    source="$root/.whisper/assets/$model"
    actual=$(shasum -a 256 "$source")
    if [ "${actual%% *}" != "$expected" ]; then
        printf 'Incorrect SHA-256 for %s\n' "$model" >&2
        exit 1
    fi
    cp "$source" "$dest/$model"
}
copy_model ggml-small-q5_1.bin ae85e4a935d7a567bd102fe55afc16bb595bdb618e11b2fc7591bc08120411bb
copy_model ggml-silero-v5.1.2.bin 29940d98d42b91fbd05ce489f3ecf7c72f0a42f027e4875919a28fb4c04ea2cf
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
