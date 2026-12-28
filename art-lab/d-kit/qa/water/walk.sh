#!/bin/bash
set -eu
export TRACE_DIR="$(cd "$(dirname "$0")" && pwd)"
export HOME="$TRACE_DIR/home" XDG_DATA_HOME="$TRACE_DIR/home" XDG_CACHE_HOME="$TRACE_DIR/home" XDG_CONFIG_HOME="$TRACE_DIR/home" LP_NUM_THREADS=1
export D_BRUSH=raw D_STYLE=light D_SEASON=summer
timeout 180 godot --headless --path "${1:-$TRACE_DIR/../woodland}" --audio-driver Dummy --resolution 1280x720 --disable-render-loop --fixed-fps 60 --script "$TRACE_DIR/bank.gd" >"$TRACE_DIR/walk.log" 2>&1
