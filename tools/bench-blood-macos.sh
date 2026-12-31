#!/usr/bin/env bash
set -euo pipefail
test "$(uname -sm)" = "Darwin arm64"
cd "$(dirname "$0")/.."
cli="${1:-build/desk/scribadev}"
out="${2:-build/mac-blood.csv}"
export LC_ALL=C
export HOME="$(mktemp -d "$PWD/build/bench-mac.XXXXXXXX")"
profile="$HOME/Library/Application Support/ScribaDev"
meeting="$HOME/meetings/test"
mkdir -p "$meeting" "$profile"
cp tests/fixtures/reuniao_exemplo/mic.wav "$meeting/"
printf '%s\n' '{"status":"recorded","title":"Teste","started_at":"2026-07-09T10:00:00"}' >"$meeting/meta.json"
printf '[whisper]\nbeam_size=1\nvad_filter=false\ncpu_threads=6\nlanguage="pt"\n[diarization]\nenabled=false\n' >"$profile/config.toml"
unset SCRIBA_WHISPER_MODEL
"$cli" components --model tiny --from "$PWD/build/speech"
printf 'Test,Round,Device,WallMs,PeakRSSBytes\n' > "$out"
measure() {
    local task="$1" iteration="$2" device="-" rss ms
    shift 2
    /usr/bin/time -l "$cli" "$@" >"$HOME/stdout" 2>"$HOME/time" || { cat "$HOME/time" >&2; return 1; }
    case "$task" in
        doctor) grep -q 'UI OK' "$HOME/stdout" ;;
        version) grep -q 'scribadev v' "$HOME/stdout" ;;
        whisper-*) grep -qi 'Bom dia' "$meeting/notas.md"
            device="$(plutil -extract whisper_device raw -o - "$meeting/meta.json")"
            if [[ "$task" == "whisper-cpu" ]]; then test "$device" = cpu; fi ;;
    esac
    if [[ "$iteration" == 0 ]]; then return; fi
    rss="$(awk '/maximum resident set size/ {print $1}' "$HOME/time")"
    ms="$(awk '$2=="real" && $4=="user" {print $1*1000}' "$HOME/time")"
    test -n "$ms" && test -n "$rss" || return 1
    printf '%s,%s,%s,%s,%s\n' "$task" "$iteration" "$device" "$ms" "$rss" >> "$out"
}
for i in 0 1 2 3 4 5; do
    measure version "$i" --version
    measure doctor "$i" doctor --ui
    measure whisper-cpu "$i" transcribe "$meeting" --model tiny --cpu
    measure whisper-auto "$i" transcribe "$meeting" --model tiny
done
cat "$out"
