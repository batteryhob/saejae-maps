#!/usr/bin/env bash
# Run only against an imported local project copy, with an X11 display.
set -euo pipefail
game=$(realpath "$1")
out=$(realpath -m "$2")
script=$(realpath "$(dirname "$0")/sheets.gd")
[[ "$out/" != "$game/"* ]] || exit 2
mkdir -p "$out"
export LP_NUM_THREADS=1
godot --path "$game" --display-driver x11 --rendering-method gl_compatibility \
  --audio-driver Dummy --resolution 672x672 --disable-render-loop --fixed-fps 60 \
  --script "$script" -- "$out"
