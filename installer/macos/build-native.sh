#!/bin/bash
set -euo pipefail
if [[ "$(uname -m)" != arm64 ]]; then
    echo "O instalador para macOS requer Apple Silicon em modo nativo (arm64)." >&2
    exit 1
fi
cd "$(dirname "$0")/../.."
if [[ -z "${QT_ROOT_DIR:-}" ]]; then cmake -P tools/qt-sdk.cmake; fi
export STAGE_DIR="${STAGE_DIR:-$(mktemp -d "${TMPDIR:-/tmp}/scribadev.XXXXXXXX")}"
exec bash tools/native-macos.sh "$@"
