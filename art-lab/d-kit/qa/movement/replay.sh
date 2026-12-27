#!/usr/bin/env bash
# Linux, imported Godot project copies. No modification of either input.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
raw=$(realpath "${1:?original project}")
run=$(realpath "${2:?art project}")
out=$(realpath -m "${3:?empty output path}")
if (($# == 3)); then set -- "$@" summer autumn spring winter; fi
test ! -e "$out"
if [[ "$out/" == "$raw/"* || "$out/" == "$run/"* ]]; then exit 2; fi
mkdir -p "$out/trials"
for kind in raw run;do
    src="$raw"; if [[ "$kind" == run ]]; then src="$run";fi
    test -s "$src/maps/d.tscn"
    d="$out/trials/$kind"
    mkdir -p "$d/project" "$d/home"
    cp -R "$src/." "$d/project/"
    (cd "$d/project"; sha256sum project.godot maps/d.tscn maps/d_data.gd src/*.gd src/*/*.gd) >"$out/$kind.game.sha256"
done
cmp "$out/raw.game.sha256" "$out/run.game.sha256"
(cd "$out/trials/run/project"; find art plants src -type f ! -name "*.uid" ! -name "*.import" ! -name "*.gd" -print0 | sort -z | xargs -0 sha256sum; find art -name "*.gd" -print0|sort -z|xargs -0 sha256sum) >"$out/visual.sha256"
(cd "$here";sha256sum walk.gd chosen.json) >"$out/recipe.sha256"
export VIEWS="$here/chosen.json" D_STYLE=light D_BRUSH=${D_BRUSH:-raw}
for season in raw "${@:4}";do
    kind=run;export CHECK_ART=1 D_SEASON="$season"
    if [[ "$season" == raw ]];then kind=raw; export CHECK_ART=0 D_SEASON=summer; fi
    case "$season" in raw|spring|summer|autumn|winter) ;; *) exit 2;; esac
    d="$out/trials/$kind"
    export HOME="$d/home/$season" TRACE_DIR="$out/trials/$season"
    export TMPDIR="$HOME/tmp" XDG_CONFIG_HOME="$HOME/config" XDG_DATA_HOME="$HOME/data" XDG_CACHE_HOME="$HOME/cache"
    mkdir -p "$TRACE_DIR" "$TMPDIR"
    if ! test -d "$d/project/.godot/imported";then
      timeout 160s godot --headless --path "$d/project" --editor --import >"$TRACE_DIR/import.log" 2>&1
    fi
    echo "$season"
    timeout 600s godot --headless --path "$d/project" --audio-driver Dummy --resolution 1280x720 --disable-render-loop --fixed-fps 60 --script "$here/walk.gd" >"$TRACE_DIR/walk.log" 2>&1 || { tail -16 "$TRACE_DIR/walk.log";exit 1; }
    if grep -E 'ERROR:|SCRIPT ERROR:' "$TRACE_DIR/walk.log";then exit 1;fi
    tail -2 "$TRACE_DIR/walk.log"
done
python3 -B "$here/check.py" "$out" "${@:4}"
