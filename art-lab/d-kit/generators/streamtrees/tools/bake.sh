#!/usr/bin/env bash
# Produce selected ArrayMesh resources next to, not inside, an imported copy.
set -euo pipefail
if (( $# < 2 )); then
    echo "Usage: bash tools/bake.sh GAME OUTPUT [zelkova hornbeam willow ...]" >&2
    exit 2
fi
tool=$(cd "$(dirname "$0")" && pwd)
game=$(realpath "$1")
out=$(realpath -m "$2")
reference=$(realpath -m "$tool/../../../patch")
local_patch=$(realpath -m "$tool/../patch")
shift 2
if [[ "$out/" == "$game/"* || "$out/" == "$reference/"* || "$out/" == "$local_patch/"* ]]; then
    echo "Keep output outside the project and reference patches." >&2
    exit 2
fi
if [[ ! -f "$game/project.godot" || ! -d "$game/.godot/imported" ]]; then
    echo "Use a Godot test copy with the kit installed. Run godot --headless --path GAME --import first." >&2
    exit 2
fi
for key in zelkova hornbeam willow gorge_bark; do
    if [[ ! -f "$game/plants/$key.tres" ]]; then
        echo "Merge the patch into the copy before regenerating the meshes." >&2
        exit 2
    fi
done
mkdir -p "$out/plants"
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
export HOME=$scratch OPENBLAS_NUM_THREADS=1 OMP_NUM_THREADS=1
python3 -B "$tool/mountain.py" "$scratch/mesh" "$@"
godot --headless --path "$game" --script "$tool/pack.gd" -- "$scratch/mesh" "$out"
