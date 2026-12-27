#!/bin/bash
# Capture a single five-second seasonal review shot, matching the earlier itinerary.
set -euo pipefail
game=$(realpath "$1")
out=$(realpath -m "$2")
qa=$(cd "$(dirname "$0")/.." && pwd)
case "$3" in
  spring) cut=verge ;;
  summer) cut=creek ;;
  autumn) cut=high ;;
  winter) cut=snow ;;
  *) exit 1 ;;
esac
export PICK="$cut" SCOUT=film STRIDE=3 EVERY=1 D_STYLE=light D_BRUSH=${D_BRUSH:-raw} WIDTH=1280 D_SEASON="$3" D_ECO=on D_MUK=all SAMPLES="$qa/paths.json"
mkdir -p "$out/frames"
test ! -e "$out/frames/$cut"
bash "$qa/repeat.sh" "$game" "$out/frames/$cut" >"$out/frames/$cut.log" 2>&1 || { tail -16 "$out/frames/$cut.log"; exit 1; }
python3 -B "$qa/media/encode.py" "$out/frames/$cut" "$out" "$3" "$cut"
