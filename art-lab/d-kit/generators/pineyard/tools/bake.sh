#!/usr/bin/env bash
# Build the selected ArrayMesh files in a separate directory.
set -euo pipefail
if (( $# < 2 )); then
    echo "Usage: bash tools/bake.sh GAME OUTPUT [pine maple hero oak cherry gold ...]" >&2
    exit 2
fi
tool=$(cd "$(dirname "$0")" && pwd)
game=$(realpath "$1")
out=$(realpath -m "$2")
reference=$(realpath -m "$tool/../../../patch")
shift 2
if [[ "$out/" == "$game/"* || "$out/" == "$reference/"* ]]; then
    echo "Keep output outside the project and the reference patch." >&2
    exit 2
fi
if [[ ! -f "$game/project.godot" || ! -d "$game/.godot/imported" ]]; then
    echo "Use a Godot test copy with the kit installed. Run godot --headless --path GAME --import first." >&2
    exit 2
fi
for key in pine maple oak cherry gold bark; do
    if [[ ! -f "$game/plants/$key.tres" ]]; then
        echo "Test copy is missing plants/$key.tres" >&2
        exit 2
    fi
done
mkdir -p "$out/plants" "$out/art/d/looks"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export HOME="$work" OPENBLAS_NUM_THREADS=1 OMP_NUM_THREADS=1
python3 -B "$tool/cook.py" "$work" "$@"
godot --headless --path "$game" --script "$tool/pack.gd" -- "$work" "$out"
