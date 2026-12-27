#!/usr/bin/env bash
# Overwrite the five new ground-cover families in an imported project copy.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
project=$(realpath "${1:?Usage: bash build.sh /path/to/imported-project [report.json]}")
if [[ ! -f "$project/project.godot" || ! -d "$project/.godot/imported" || ! -f "$project/plants/blade.tres" ]]; then
    echo "Use a Godot-imported review copy, not the kit or patch directory." >&2
    exit 1
fi
if (( $# > 2 )); then
    echo "Usage: bash build.sh /path/to/imported-project [report.json]" >&2
    exit 2
fi
out=$(mktemp -d)
trap 'rm -rf "$out"' EXIT
export OPENBLAS_NUM_THREADS=1 OMP_NUM_THREADS=1 LP_NUM_THREADS=1 PYTHONOPTIMIZE=0
python3 -B "$here/mountain.py" "$out"
godot --headless --path "$project" --script "$here/pack.gd" -- "$out"
if [ -n "${2:-}" ]; then cp "$out/geometry.json" "$2"; fi
