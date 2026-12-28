#!/usr/bin/env bash
# Inspect a project copy without rebuilding, replacing or rendering its models.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
project=$(realpath "${1:?Usage: bash verify.sh /path/to/imported-project /path/to/reports}")
out=$(realpath -m "${2:?Provide a report directory outside the project.}")
if [[ ! -f "$project/project.godot" || ! -d "$project/.godot/imported" || ! -f "$project/plants/blade.tres" ]]; then
    echo "Use a Godot-imported review copy, not the kit or patch directory." >&2
    exit 1
fi
if [[ "$out/" == "$project/"* ]]; then
    echo "Keep reports outside the game project." >&2
    exit 2
fi
mkdir -p "$out"
export OPENBLAS_NUM_THREADS=1 OMP_NUM_THREADS=1 LP_NUM_THREADS=1 PYTHONOPTIMIZE=0
raw=$(mktemp -d)
trap 'rm -rf "$raw"' EXIT
python3 -B "$here/mountain.py" "$raw"
cp "$raw/geometry.json" "$out/"
godot --headless --path "$project" --script "$here/inspect.gd" -- "$out/loaded.json"
python3 -B "$here/report.py" "$out/geometry.json" "$out/loaded.json" "$out/plants.csv"
