#!/usr/bin/env bash
# Linux X11, Godot 4.7.2. Run against an imported disposable copy of D.
# bash repeat.sh /path/to/project /path/to/new/output
set -eu
project=$(realpath "$1")
out=$(realpath -m "$2")
here=$(cd "$(dirname "$0")" && pwd)
if [[ "$out/" == "$project/"* ]]; then echo "Keep output outside project" >&2; exit 1; fi
mkdir -p "$out/home" "$out/tmp"
export HOME="$out/home" TMPDIR="$out/tmp" XDG_CACHE_HOME="$out/home/cache" XDG_DATA_HOME="$out/home/data" XDG_CONFIG_HOME="$out/home/config"
export LP_NUM_THREADS=${LP_NUM_THREADS:-2} D_SEASON=${D_SEASON:-autumn} D_BRUSH=${D_BRUSH:-raw}
export OUT="$out" SAMPLES="${SAMPLES:-$here/chosen.json}" WIDTH=${WIDTH:-1280}
godot --path "$project" --display-driver x11 --rendering-method gl_compatibility --audio-driver Dummy --resolution "${WIDTH}x$((WIDTH*9/16))" --disable-render-loop --fixed-fps 60 --script "$here/${SCOUT:-scout}.gd"
