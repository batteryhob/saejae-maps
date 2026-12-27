#!/bin/bash
# Godot 4.7.2, X11. Use two imported test copies.
set -euo pipefail
game=$(realpath "$1")
vanilla=$(realpath "$2")
out=$(realpath -m "$3")
qa=$(cd "$(dirname "$0")" && pwd)
expected=$(python3 -c 'import json,sys; print(len(json.load(open(sys.argv[1]))))' "$qa/scenes.json")
test "$expected" -gt 0
test ! -e "$out"
export SCOUT=scout D_MUK=all D_ECO=on D_BRUSH=${D_BRUSH:-raw}
mkdir -p "$out"
for season in autumn spring summer winter raw;do
  src=$game
  [[ "$season" == raw ]] && src=$vanilla
  echo START "$season" "$(date -u)"
  D_STYLE=light D_SEASON=$season WIDTH=1280 SAMPLES="$qa/scenes.json" bash "$qa/repeat.sh" "$src" "$out/$season" >"$out/$season.log" 2>&1 || { tail -16 "$out/$season.log"; exit 1; }
  test "$(grep -c '^VIEW ' "$out/$season.log")" = "$expected"
  if grep -E 'ERROR:|floor":false' "$out/$season.log";then echo inspect "$season"; exit 2;fi
  if [[ "$season" != raw ]];then test "$(grep -c '^CENSUS ' "$out/$season.log")" = "$expected";fi
  echo END "$season" "$(date -u)"
done
