#!/bin/bash
# Godot 4.7.2, X11. Use a disposable imported game with patch/ applied.
set -euo pipefail
# Earlier motion study. Override both flags to on/all for the new surface treatment.
export D_ECO=${D_ECO:-off} D_MUK=${D_MUK:-off}
game=$(realpath "$1")
out=$(realpath -m "$2")
qa=$(cd "$(dirname "$0")/.." && pwd)
shift 2
if (($#==0));then set -- spring summer autumn winter;fi
for k in "$@"; do
  case $k in
    spring) shots=(verge grove high) ;;
    summer) shots=(creek falls pool) ;;
    autumn) shots=(meander slope high) ;;
    winter) shots=(pass pool snow) ;;
    *) exit 2 ;;
  esac
  export PICK=$(IFS=,;echo "${shots[*]}")
  export SCOUT=film STRIDE=3 EVERY=1 D_STYLE=light D_BRUSH=${D_BRUSH:-raw} WIDTH=1280 D_SEASON=$k SAMPLES="$qa/paths.json"
  mkdir -p "$out/frames"
  test ! -e "$out/frames/$k"
  bash "$qa/repeat.sh" "$game" "$out/frames/$k" >"$out/frames/$k.log" 2>&1
  python3 "$qa/media/encode.py" "$out/frames/$k" "$out" "$k" "${shots[@]}"
done
