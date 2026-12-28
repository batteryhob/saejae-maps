#!/usr/bin/env bash
set -euo pipefail
export OUT="$(realpath -m "$2")" LP_NUM_THREADS=2
mkdir -p "$OUT"
project="$(realpath "$1")"
here="$(cd "$(dirname "$0")" && pwd)"
shift 2
export HOME="$OUT/home" TMPDIR="$OUT/tmp" XDG_CACHE_HOME="$OUT/home/cache" XDG_CONFIG_HOME="$OUT/home/config" XDG_DATA_HOME="$OUT/home/data"
mkdir -p "$HOME" "$TMPDIR"
godot --path "$project" --display-driver x11 --rendering-method gl_compatibility --audio-driver Dummy --resolution 1920x800 --disable-render-loop --fixed-fps 60 --script "$here/photos.gd" -- "$@"
