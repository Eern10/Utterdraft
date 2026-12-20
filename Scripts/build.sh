#!/bin/bash
set -euo pipefail
project="$(cd "$(dirname "$0")/.." && pwd)"
build="${SKILLTYPE_CACHE:-$project/build/cache}"
application="${1:-$project/build/SkillType.app}"
mkdir -p "$build"
build="$(cd "$build" && pwd)"
case "$application" in *.app) ;; *) echo "Choose a destination ending in .app" >&2; exit 2;; esac
if [[ -e "$application" && ! -f "$application/Contents/Resources/SkillType-build" ]]; then
    echo "Choose an empty destination or an existing SkillType build." >&2; exit 2
fi

download() {
    local dest="$1" url="$2" digest="$3"
    if [[ ! -f "$dest" ]] || [[ "$(shasum -a 256 "$dest" | cut -d' ' -f1)" != "$digest" ]]; then
        curl -fLsS --retry 3 "$url" -o "$dest.part"
        [[ "$(shasum -a 256 "$dest.part" | cut -d' ' -f1)" == "$digest" ]] || { echo "Download checksum mismatch" >&2; exit 1; }
        mv "$dest.part" "$dest"
    fi
}

engine_version=1.9.6
download "$build/engine.tar.gz" "https://codeload.github.com/ggml-org/whisper.cpp/tar.gz/refs/tags/v$engine_version" 7ab15dc88022d2425ad94dcffd8abbf1b6d7018089b4e48d6b40780738e0b445
download "$build/model.bin" https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-base-q5_1.bin 422f1ae452ade6f30a004d7e5c6a43195e4433bc370bf23fac9cc591f01a8898
download "$build/vad.bin" https://huggingface.co/ggml-org/whisper-vad/resolve/main/ggml-silero-v6.2.0.bin 2aa269b785eeb53a82983a20501ddf7c1d9c48e33ab63a41391ac6c9f7fb6987
download "$build/silero-vad-LICENSE.txt" https://raw.githubusercontent.com/snakers4/silero-vad/master/LICENSE 2e63e9a38b6e8fc0c7bc37ce174caca1862870856c6daf5697cfb785e925520b
[[ -d "$build/whisper.cpp-$engine_version" ]] || tar -xzf "$build/engine.tar.gz" -C "$build"
engine_src="$build/whisper.cpp-$engine_version"
cmake -S "$engine_src" -B "$build/build" -DCMAKE_POLICY_VERSION_MINIMUM=3.5 -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_OSX_ARCHITECTURES=arm64 -DCMAKE_OSX_DEPLOYMENT_TARGET=14.0 -DBUILD_SHARED_LIBS=OFF \
    -DGGML_NATIVE=OFF -DGGML_OPENMP=OFF -DGGML_METAL=ON -DGGML_METAL_EMBED_LIBRARY=ON \
    -DWHISPER_BUILD_TESTS=OFF -DWHISPER_BUILD_SERVER=OFF
cmake --build "$build/build" --target whisper-cli --config Release -j 4
stage="$(mktemp -d)"
trap 'rm -rf "$stage"' EXIT
bundle="$stage/SkillType.app/Contents"
mkdir -p "$bundle"/{MacOS,Helpers,Resources} "$stage/SkillType.iconset"
xcrun swiftc -swift-version 5 -target arm64-apple-macos14.0 -parse-as-library -O "$project"/Sources/*.swift -o "$bundle/MacOS/SkillType"
xcrun swift "$project/Scripts/Icon.swift" "$stage/SkillType.iconset"
iconutil -c icns "$stage/SkillType.iconset" -o "$bundle/Resources/SkillType.icns"
cp "${SKILLTYPE_BILLING_CONFIG:-$project/Resources/Billing.json}" "$bundle/Resources/Billing.json"
cp "$project/Resources/Info.plist" "$bundle/"
cp "$project"/Resources/*-LICENSE.txt "$bundle/Resources/"
cp "$engine_src/samples/jfk.wav" "$bundle/Resources/Sample.wav"
cp "$build/model.bin" "$bundle/Resources/ggml-base-q5_1.bin"
cp "$build/vad.bin" "$bundle/Resources/ggml-silero-v6.2.0.bin"
cp "$build/silero-vad-LICENSE.txt" "$bundle/Resources/Silero-VAD-LICENSE.txt"
cp "$build/build/bin/whisper-cli" "$bundle/Helpers/"
mkdir -p "$bundle/Resources/ReviewAgent"
cp "$project/ReviewAgent/review.py" "$bundle/Resources/ReviewAgent/review.py"
touch "$bundle/Resources/SkillType-build"
xattr -cr "$stage/SkillType.app"
identity="${SKILLTYPE_SIGN_IDENTITY:--}"
sign_options=(--force --sign "$identity")
if [[ "$identity" != "-" ]]; then
    sign_options+=(--options runtime --timestamp)
fi
codesign "${sign_options[@]}" "$bundle/Helpers/whisper-cli"
codesign "${sign_options[@]}" --entitlements "$project/Resources/Entitlements.plist" "$stage/SkillType.app"
codesign --verify --strict --deep "$stage/SkillType.app"
mkdir -p "$(dirname "$application")"
ditto --norsrc --noextattr "$stage/SkillType.app" "$application"
# An existing exported bundle can carry Finder metadata from the destination.
if xattr -p com.apple.FinderInfo "$application" >/dev/null 2>&1; then
    xattr -d com.apple.FinderInfo "$application"
fi
codesign --verify --strict --deep "$application"
echo "Built $application"
