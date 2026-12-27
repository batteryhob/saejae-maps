#!/usr/bin/env bash
# Build the original nine stones from the final kit. Never write into the input tree.
set -euo pipefail
export OPENBLAS_NUM_THREADS=1 OMP_NUM_THREADS=1 MKL_NUM_THREADS=1
export LP_NUM_THREADS=1 NUMEXPR_NUM_THREADS=1 PYTHONDONTWRITEBYTECODE=1
if [[ ${ROCK_NICED:-0} != 1 ]]; then
    export ROCK_NICED=1
    allowed=$(awk '/^Cpus_allowed_list:/{print $2}' /proc/self/status)
    exec nice -n 16 taskset -c "${ROCK_CPU:-${allowed%%[,-]*}}" bash "$0" "$@"
fi
here=$(cd "$(dirname "$0")" && pwd)
source_root=$(realpath "${1:-$here/../../../patch}")
# Preserve the previous command form with the kit's .../art/hanji.png as input.
if [[ $source_root == */art/hanji.png ]]; then source_root=${source_root%/art/hanji.png}; fi
inputs=(art/hanji.png art/d/view/clear.gdshaderinc art/d/stone/stone.{tres,gdshader} art/d/stone/minerals.gdshaderinc)
for item in "${inputs[@]}"; do
    [[ -f $source_root/$item ]] || { echo "Missing $source_root/$item" >&2; exit 1; }
done
if [[ -n ${2:-} ]]; then
    mkdir -- "$2"
    output=$(realpath "$2")
else
    output=$(mktemp -d "${TMPDIR:-/tmp}/saejae-quarry.XXXXXXXX")
    output=$(realpath "$output")
fi
stage="$output/stage"
audit="$output/audit"
export HOME="$output/home"
mkdir -p "$stage" "$audit" "$output/patch/art/d/stone" "$HOME"
echo "Workshop $output"
(cd "$source_root" && sha256sum "${inputs[@]}" >"$audit/inputs.sha256" && cp --parents "${inputs[@]}" "$stage/")
(cd "$stage" && sha256sum --quiet -c "$audit/inputs.sha256")
cat >"$stage/project.godot" <<'GODOT'
config_version=5
[application]
config/name="Yeoul quarry workshop"
[rendering]
renderer/rendering_method="gl_compatibility"
[threading]
worker_pool/max_threads=1
GODOT
# make.py writes source.json next to itself. Run a private copy.
cp "$here"/{bake.gd,make.py} "$stage/"
{
    python3 -c 'import sys, scipy, numpy; print("Python",sys.version.split()[0],"NumPy",numpy.__version__,"SciPy",scipy.__version__)'
    godot --version
} >"$audit/tools.txt"
python3 "$stage/make.py"
godot --headless --path "$stage" --editor --import >"$audit/import.log" 2>&1 || { cat "$audit/import.log" >&2; exit 1; }
godot --headless --path "$stage" --script res://bake.gd 2>&1 | tee "$audit/bake.log"
if grep -E 'ERROR:|SCRIPT ERROR:' "$audit/"*.log; then exit 1; fi
grep -q '^TOTAL models 9 .* errors 0$' "$audit/bake.log"
cp "$stage"/art/d/stone/{slab,stream,shard}_{0,1,2}.res "$output/patch/art/d/stone/"
cp "$stage/inventory.csv" "$audit/"
(cd "$stage" && sha256sum source.json) >"$audit/source.sha256"
(cd "$output" && sha256sum patch/art/d/stone/*.res) >"$audit/pack.sha256"
echo "Exported $output"
