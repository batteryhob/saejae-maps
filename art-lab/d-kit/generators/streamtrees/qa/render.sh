#!/usr/bin/env bash
# Imported copy of the complete game. Requires X11.
set -euo pipefail
game=$(realpath "$1")
out=$(realpath -m "$2")
script=$(realpath "$(dirname "$0")/scenes.gd")
[[ "$out/" != "$game/"* ]] || exit 2
mkdir -p "$out"
shift 2
export LP_NUM_THREADS=1
godot --path "$game" --display-driver x11 --rendering-method gl_compatibility \
  --audio-driver Dummy --resolution 810x810 --disable-render-loop --fixed-fps 60 \
  --script "$script" -- "$out" "$@"
