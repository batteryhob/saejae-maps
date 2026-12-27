#!/usr/bin/env bash
# Overwrite only the requested meadow models in an imported project copy.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
project=$(realpath "${1:?Usage: bash build.sh /path/to/imported-project [grass silver ...]}")
shift
if [[ ! -f "$project/project.godot" || ! -d "$project/.godot/imported" || ! -f "$project/plants/blade.tres" ]]; then
    echo "Use a Godot-imported review copy, not the kit or patch directory." >&2
    exit 1
fi
for kind in "$@"; do
    case "$kind" in
        grass|silver|flower|yellow|fern|azalea) ;;
        *) echo "Unknown family: $kind. Choose grass, silver, flower, yellow, fern or azalea." >&2; exit 2 ;;
    esac
done
out=$(mktemp -d)
trap 'rm -rf "$out"' EXIT
export OPENBLAS_NUM_THREADS=1 OMP_NUM_THREADS=1 LP_NUM_THREADS=1 PYTHONOPTIMIZE=0
python3 -B "$here/meadow.py" "$out" "$@"
godot --headless --path "$project" --script "$here/pack.gd" -- "$out"
