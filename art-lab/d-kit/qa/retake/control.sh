#!/bin/bash
# Imported plain D copy, without art. Serves as reference for directional camera lag.
set -eu
project=$(realpath "$1")
out=$(realpath -m "$2")
here=$(cd "$(dirname "$0")" && pwd)
export HOME="$out/home" TMPDIR="$out/tmp" XDG_CACHE_HOME="$out/home/cache" XDG_DATA_HOME="$out/home/data" XDG_CONFIG_HOME="$out/home/config"
export WIDTH=960 STRIDE=3 SAMPLES="$here/plan.json" OUT="$out"
mkdir -p "$HOME" "$TMPDIR"
for PICK in streamside falls shelf;do
    export PICK
    case "$PICK" in
      streamside)export BENCH=0 REVERSE=85 FRAMES=310-484-2;;
      falls)export BENCH=110 REVERSE=110 FRAMES=0-219-2;;
      shelf)export BENCH=0 REVERSE=480 FRAMES=0-959-2;;
    esac
    LP_NUM_THREADS=1 godot --display-driver x11 --rendering-method gl_compatibility --path "$project" --audio-driver Dummy --resolution 960x540 --disable-render-loop --fixed-fps 60 --script "$here/control.gd" >"$out/$PICK-raw.log" 2>&1
    grep '^DONE' "$out/$PICK-raw.log"
done
