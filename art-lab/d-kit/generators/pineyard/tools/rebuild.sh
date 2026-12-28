#!/usr/bin/env bash
# Full, headless regeneration and decoded array comparison against the shipped kit.
set -euo pipefail
if (( $# != 2 )); then
    echo "Usage: bash tools/rebuild.sh IMPORTED_GAME NEW_OUTPUT" >&2
    exit 2
fi
root=$(cd "$(dirname "$0")/.." && pwd)
kit=$(realpath "$root/../..")
game=$(realpath "$1")
out=$(realpath -m "$2")
if [[ -e "$out" || "$out/" == "$game/"* || "$out/" == "$kit/patch/"* || "$out/" == "$root/patch/"* ]]; then
    echo "Use a new output directory outside the game and reference patches." >&2
    exit 2
fi
if [[ ! -f "$game/project.godot" || ! -d "$game/.godot/imported" ]]; then
    echo "Import a test copy of the game with the kit installed before running this check." >&2
    exit 2
fi
manifest="$root/audit/files.sha256"
export OPENBLAS_NUM_THREADS=1 OMP_NUM_THREADS=1 LP_NUM_THREADS=1
# Compare the shipped resources before attempting an expensive rebuild.
(cd "$kit" && sha256sum --quiet -c "$manifest")
(cd "$game" && sed 's@  patch/@  @' "$manifest" | sha256sum --quiet -c -)
mkdir -p "$out"
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
export HOME="$scratch"
python3 -B "$root/tools/anchors.py" | tee "$out/anchors.txt"
bash "$root/tools/bake.sh" "$game" "$out/baked"
godot --headless --path "$game" --script "$root/tools/verify.gd" -- "$out/loaded-trees.json" "$out/baked" | tee "$out/decoded.log"
echo "Rebuild verified in $out"
