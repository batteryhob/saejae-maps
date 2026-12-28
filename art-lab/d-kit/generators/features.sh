#!/bin/bash
# Rebuild bamboo stand, berry cluster and six reed meshes
# in one empty scratch project. Run from anywhere. No changes to the game.
set -euo pipefail
base=$(cd "$(dirname "$0")" && pwd)
patch=$(cd "$base/../patch" && pwd)
out=$(realpath -m "${1:?new output directory}")
test ! -e "$out"
mkdir -p "$out"/{home,mesh,out,seasonal}
export HOME="$out/home" XDG_DATA_HOME="$out/home/data" XDG_CACHE_HOME="$out/home/cache" XDG_CONFIG_HOME="$out/home/config"
export OPENBLAS_NUM_THREADS=1 OMP_NUM_THREADS=1
cp -R "$patch"/{plants,art,src} "$out/"
cp -R "$base"/{project.godot,tools,seasons.py,seasonal.gdshader,pack_seasons.gd} "$out/"
cp "$base/reedbed/make_reed.gd" "$out/"
cd "$out"
mv art/d/reed/*.res out/
mkdir previous
mv out/*.res previous/
python3 -B seasons.py
godot --headless --path "$out" --import
for file in pack_seasons.gd make_reed.gd;do
  godot --headless --path "$out" --script "$out/$file"
done
cp art/d/reed/*.res out/
godot --headless --path "$out" --script "$base/features.gd"
