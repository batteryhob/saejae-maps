#!/usr/bin/env bash
# Run from the kit or by an absolute path. Use a disposable imported copy of D.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
project=$(realpath "$1")
out=$(realpath -m "$2")
test -f "$project/project.godot"
test ! -e "$out"
if [[ "$out/" == "$project/"* ]]; then echo "Keep QA output outside the project" >&2; exit 1; fi
for f in field.gd looks/light/wood.gdshader mountain/weathered.gdshader site/ledger.json site/silhouettes.json; do
    cmp "$project/art/d/$f" "$here/../../patch/art/d/$f"
done
mkdir -p "$out/home" "$out/tmp"
export HOME="$out/home" TMPDIR="$out/tmp" XDG_CACHE_HOME="$out/home/cache"
export XDG_DATA_HOME="$out/home/data" XDG_CONFIG_HOME="$out/home/config"
export OPENBLAS_NUM_THREADS=1 OMP_NUM_THREADS=1
export ROOTS_CSV="$out/native.csv"
godot --headless --path "$project" --disable-render-loop --script "$here/native.gd"
python3 -B "$here/check.py" --native "$ROOTS_CSV" --out "$out/analysis"
