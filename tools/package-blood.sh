#!/usr/bin/env bash
set -euo pipefail
mode="${3:-native}"
case "$mode" in
    native) test "$(uname -sm)" = "Darwin arm64" ;;
    --cross-check) test "$(uname -s)" = Darwin && test -n "${2:-}" ;;
    *) exit 2 ;;
esac
cd "$(dirname "$0")/.."
build="${1:-build/desk}"
out="${2:-dist/ScribaDev-Blood-macos-arm64.zip}"
stage="$(mktemp -d "$build/stage.XXXXXXXX")"
cmake --install "$build" --config Release --component desktop --prefix "$stage"
app="$stage/ScribaDev.app"
contents="$app/Contents"
icons="$stage/scriba.iconset"
mkdir "$icons"
for size in 16 32 128 256 512; do
    for factor in 1 2; do
        suffix=""
        if [[ "$factor" = 2 ]]; then suffix="@2x"; fi
        sips -Z $((size * factor)) scriba/assets/scriba.png --out "$icons/icon_${size}x${size}${suffix}.png" >/dev/null
    done
done
iconutil -c icns "$icons" -o "$contents/Resources/scriba.icns"
plutil -lint "$contents/Info.plist"
for file in "$contents"/Frameworks/*.dylib; do
    if [[ "$(lipo -archs "$file")" != arm64 ]]; then
        lipo "$file" -thin arm64 -output "$file.arm64"
        mv "$file.arm64" "$file"
    fi
    install_name_tool -id "@rpath/$(basename "$file")" "$file"
    while read -r name _; do
        case "$name" in
            *libonnxruntime*.dylib) target=libonnxruntime.dylib ;;
            *libsherpa-onnx-c-api*.dylib) target=libsherpa-onnx-c-api.dylib ;;
            *) continue ;;
        esac
        if [[ "$(basename "$file")" != "$target" ]]; then
            install_name_tool -change "$name" "@loader_path/$target" "$file"
        fi
    done < <(otool -L "$file" | tail -n +2)
    codesign --force --sign - "$file"
done
ln -s ScribaDevApp "$contents/MacOS/scribadev"
for file in "$contents"/MacOS/* "$contents"/Frameworks/*.dylib; do
    test "$(lipo -archs "$file")" = arm64
    if otool -L "$file" | grep -Eq '(Qt[A-Z]|scriba_desktop|/opt/homebrew/|/usr/local/)'; then
        echo "Unexpected dependency in $file" >&2
        exit 1
    fi
done

codesign --force --sign - "$app"
codesign --verify --deep --strict "$app"
if [[ "$mode" == native ]]; then
    export HOME="$(cd "$stage" && pwd)/profile"
    mkdir -p "$HOME"
    "$contents/MacOS/ScribaDevApp" doctor --ui
    "$contents/MacOS/scribadev" --check-worker
    cmake "-Dcli=$(cd "$contents" && pwd)/MacOS/scribadev" "-Dwhisper=$PWD/build/speech" \
        "-Dremote=$PWD/build/diarization-sdk/1-two-speakers-en.wav" -Dcodecs=ON -P blood-desktop/integration.cmake
else
    echo "SDK verification only. No application code executed."
fi
mkdir -p "$(dirname "$out")"
test ! -e "$out"
ditto -c -k --keepParent "$app" "$out"
shasum -a 256 "$out"
