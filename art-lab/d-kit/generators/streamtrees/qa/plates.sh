#!/usr/bin/env bash
# Group the real Godot orthographic renders; no lighting/colour edits.
set -euo pipefail
export MAGICK_THREAD_LIMIT=1
dir="$1"
dest="$2"
mkdir -p "$dest"
groups=(zelkova hornbeam willow)
shapes=()
seasons=()
for family in "${groups[@]}";do
    shapes+=("$dir/$family-summer.png")
    for season in spring summer autumn winter;do
        seasons+=("$dir/$family-$season.png")
    done
done
magick montage "${shapes[@]}" -crop 270x810+0+0 -tile 3x1 -geometry +1+1 -background '#dfd9cf' "$dest/shapes.png"
magick montage "${seasons[@]}" -crop 270x270+0+0 -tile 4x3 -geometry +1+1 -background '#dfd9cf' "$dest/seasons.png"
