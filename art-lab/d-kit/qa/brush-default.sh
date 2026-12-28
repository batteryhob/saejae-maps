#!/usr/bin/env bash
# Imported project, Godot 4.7.2 GL Compatibility and an X11 display.
set -euo pipefail
project=$(realpath "$1")
out=$(realpath -m "$2")
here=$(cd "$(dirname "$0")" && pwd)
[[ "$out/" != "$project/"* && ! -e "$out" ]]
unset D_BRUSH D_ECO D_MUK D_STYLE
export LP_NUM_THREADS=${LP_NUM_THREADS:-2}
for season in autumn spring summer winter; do
    export D_SEASON=$season OUT="$out/$season"
    export HOME="$OUT/home" TMPDIR="$OUT/tmp" XDG_CACHE_HOME="$OUT/cache" XDG_CONFIG_HOME="$OUT/config" XDG_DATA_HOME="$OUT/data"
    mkdir -p "$HOME" "$TMPDIR"
    timeout 240 godot --path "$project" --display-driver x11 --rendering-method gl_compatibility --audio-driver Dummy --resolution 1280x720 --disable-render-loop --fixed-fps 60 --script "$here/brush-default.gd" >"$OUT/test.log" 2>&1 || { tail -16 "$OUT/test.log";exit 1; }
    if grep -E 'ERROR:' "$OUT/test.log";then exit 2;fi
    grep '^BRUSH_OK' "$OUT/test.log"
done
