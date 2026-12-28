#!/bin/bash
# Godot 4.7.2 GL Compatibility. Capture all four ablation variants in a single physics tick.
set -euo pipefail
game=$(realpath "$1")
out=$(realpath -m "$2")
qa=$(cd "$(dirname "$0")" && pwd)
export SCOUT=mountain-view D_STYLE=light D_BRUSH=medium D_ECO=on D_MUK=all WIDTH=1280
export SAMPLES="$qa/mountain.json"
mkdir -p "$out"
shift 2
if (($#==0));then set -- summer autumn;fi
for k in "$@"; do
 D_SEASON=$k bash "$qa/repeat.sh" "$game" "$out/$k" >"$out/$k.log" 2>&1 || { tail -15 "$out/$k.log"; exit 1; }
 if grep -E 'ERROR:|floor":false' "$out/$k.log"; then exit 2;fi
done
python3 -B "$qa/mountain.py" "$out" "$@"
