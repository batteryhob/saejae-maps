#!/usr/bin/env bash
# Copy only the 30 model files, one existing material, and its shader inputs.
# A mini project has no autoloads, map scenes, player, or physics content.
# Requires a graphics display and Godot 4.7.2 GL Compatibility.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
source_path=$(realpath "${1:?Usage: bash panel.sh /path/to/patch /path/to/plates}")
out=$(realpath -m "${2:?Provide a plate directory outside the source.}")
if [[ "$out/" == "$source_path/"* ]]; then
    echo "Keep plates outside the patch or project." >&2
    exit 2
fi
export OPENBLAS_NUM_THREADS=1 OMP_NUM_THREADS=1 LP_NUM_THREADS=1
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
# Retain HOME so X11 can locate the user's display cookie.
export XDG_CONFIG_HOME="$stage/.config" XDG_CACHE_HOME="$stage/.cache" XDG_DATA_HOME="$stage/.data"
cp "$here/catalog.godot" "$stage/project.godot"
for f in art/hanji.png src/{herbs.gdshader,paint.gdshaderinc} \
    art/d/looks/light/{herbs.gdshader,meadow.gdshaderinc} art/d/view/clear.gdshaderinc \
    plants/blade.tres plants/{rockfern,clubmat,hosta,rhodo,daylily}_{0,1}_{0,1,2}.res; do
    mkdir -p "$stage/$(dirname "$f")"
    cp "$source_path/$f" "$stage/$f"
done
mkdir -p "$out"
godot --headless --path "$stage" --editor --import --quit >"$out/import.log" 2>&1
if grep -q 'ERROR:' "$out/import.log"; then
    grep 'ERROR:' "$out/import.log" >&2
    exit 2
fi
for lod in 0 1; do
    export LOD=$lod OUT="$out/$lod"
    mkdir -p "$OUT"
    godot --path "$stage" --rendering-method gl_compatibility --audio-driver Dummy \
        --resolution 1152x480 --disable-render-loop --fixed-fps 60 \
        --script "$here/panel.gd" >"$out/$lod.log" 2>&1
    if grep -q 'ERROR:' "$out/$lod.log";then
        grep 'ERROR:' "$out/$lod.log" >&2
        exit 2
    fi
    for kind in rockfern clubmat hosta rhodo daylily; do
        test -s "$OUT/$kind.png"
    done
    echo "Saved $OUT"
done
