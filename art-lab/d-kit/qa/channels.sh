#!/bin/bash
set -euo pipefail
game=$(realpath "$1")
out=$(realpath -m "$2")
qa=$(cd "$(dirname "$0")" && pwd)
export SCOUT=channels D_STYLE=light D_BRUSH=medium D_ECO=on D_MUK=all WIDTH=1280
export SAMPLES="$qa/mountain.json" D_SEASON="$3" PICK="$4"
mkdir -p "$out"
bash "$qa/repeat.sh" "$game" "$out/$3-$4" >"$out/$3-$4.log" 2>&1 || { tail -14 "$out/$3-$4.log";exit 1; }
if grep -E 'ERROR:|^SCRIPT ERROR|^SHADER ERROR' "$out/$3-$4.log";then exit 2;fi
test "$(grep -c ^PLATE "$out/$3-$4.log")" = 3
grep -E '^PLATE|^PROBE' "$out/$3-$4.log"
