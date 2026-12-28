#!/bin/bash
# Match the 5 s creek cut at the start of the four-season field study's summer chapter.
set -euo pipefail
game=$(realpath "$1")
out=$(realpath -m "$2")
qa=$(cd "$(dirname "$0")/.." && pwd)
export PICK=creek SCOUT=film STRIDE=3 EVERY=1 D_STYLE=light D_BRUSH=${D_BRUSH:-raw} WIDTH=1280 D_SEASON=summer D_ECO=on D_MUK=all SAMPLES="$qa/paths.json"
mkdir -p "$out/frames"
test ! -e "$out/frames/creek"
bash "$qa/repeat.sh" "$game" "$out/frames/creek" >"$out/frames/creek.log" 2>&1 || { tail -16 "$out/frames/creek.log"; exit 1; }
python3 -B "$qa/media/encode.py" "$out/frames/creek" "$out" summer creek
