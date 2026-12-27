#!/usr/bin/env bash
# X11, Godot 4.7.2, Python 3 + NumPy/Pillow. Use imported test copies.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
before=$(realpath "${1:?original D art project}")
after=$(realpath "${2:?updated D art project}")
result=$(realpath -m "${3:?empty output path}")
[[ ! -e "$result" && "$result/" != "$before/"* && "$result/" != "$after/"* ]]
export LP_NUM_THREADS=1 D_SEASON=winter D_STYLE=light D_BRUSH=raw D_ECO=on PICK=grove TICKS=14,15,92,93 OPENBLAS_NUM_THREADS=1
for key in before after; do
    project=${!key}
    mkdir -p "$result/$key/frames" "$result/map-$key"
    bash "$here/render.sh" "$project" "$result/$key/frames" > "$result/$key/run.log" 2>&1
    python3 -B "$here/visible.py" "$result/$key"
    godot --path "$project" --display-driver x11 --rendering-method gl_compatibility \
         --audio-driver Dummy --resolution 640x360 --disable-render-loop --fixed-fps 60 \
         --script "$here/revisit.gd" -- "$result/map-$key" > "$result/map-$key/test.log" 2>&1
    for log in "$result/$key/run.log" "$result/map-$key/test.log"; do
        if grep -E 'ERROR:|SCRIPT ERROR:' "$log"; then exit 1; fi
    done
    grep -E '^(SWITCH|DRAW|CYCLE)' "$result/map-$key/test.log" > "$result/$key.txt"
    grep -F 'CYCLE grove [1, 0, 1]' "$result/$key.txt"
    test "$(grep -c ^DRAW "$result/$key.txt")" -eq 4
    test "$(find "$result/map-$key" -name 'grove-*.png' | wc -l)" -eq 4
done
cmp "$result/before.txt" "$result/after.txt"
python3 -B "$here/verify.py" "$result"
python3 -B "$here/regions.py" "$result" > "$result/regions.csv"
