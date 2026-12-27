#!/usr/bin/env bash
# Build the twelve composite stones using the final, already integrated shader.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
source "$here/throttle.sh"
export PYTHONDONTWRITEBYTECODE=1
source_root=$(realpath "${1:-$here/../../../patch}")
inputs=(art/hanji.png art/d/view/clear.gdshaderinc art/d/stone/stone.{tres,gdshader} art/d/stone/minerals.gdshaderinc)
for item in "${inputs[@]}"; do
    [[ -f $source_root/$item ]] || { echo "Missing $source_root/$item" >&2; exit 1; }
done
if ! grep -Fq '#include "res://art/d/stone/minerals.gdshaderinc"' "$source_root/art/d/stone/stone.gdshader"; then
    echo "Expected the final kit's patch/art/d/stone/stone.gdshader with the minerals include" >&2
    exit 1
fi
if [[ -n ${2:-} ]]; then
    mkdir -- "$2"
    output=$(realpath "$2")
else
    output=$(mktemp -d "${TMPDIR:-/tmp}/saejae-granite.XXXXXXXX")
    output=$(realpath "$output")
fi
stage="$output/stage"
audit="$output/audit"
export HOME="$output/home"
mkdir -p "$stage" "$audit" "$output/patch/art/d/stone" "$HOME"
echo "Workshop $output"
(cd "$source_root" && sha256sum "${inputs[@]}" >"$audit/inputs.sha256" && cp --parents "${inputs[@]}" "$stage/")
(cd "$stage" && sha256sum --quiet -c "$audit/inputs.sha256")
cp "$here"/{bake.gd,project.godot} "$stage/"
{
    python3 -c 'import sys, scipy, numpy; print("Python",sys.version.split()[0],"NumPy",numpy.__version__,"SciPy",scipy.__version__)'
    godot --version
} >"$audit/tools.txt"
python3 "$here/shape.py" "$stage" | tee "$audit/shape.log"
mv "$stage/parts.csv" "$audit/"
python3 "$here/exposure.py" "$stage/source.json" "$audit/exposure.csv" | tee "$audit/exposure.log"
godot --headless --path "$stage" --editor --import >"$audit/import.log" 2>&1 || { cat "$audit/import.log" >&2; exit 1; }
godot --headless --path "$stage" --script res://bake.gd 2>&1 | tee "$audit/bake.log"
if grep -E 'ERROR:|SCRIPT ERROR:' "$audit/"*.log; then exit 1; fi
grep -q '^TOTAL models, parts, vertices, triangles .* errors 0$' "$audit/bake.log"
cp "$stage"/art/d/stone/{tor,talus,gravel,bedrock}_{0,1,2}.res "$stage/art/d/stone/minerals.gdshaderinc" "$output/patch/art/d/stone/"
cp "$stage/inventory.csv" "$audit/"
python3 "$here/footprint.py" "$audit" | tee "$audit/footprint.log"
(cd "$stage" && sha256sum source.json) >"$audit/source.sha256"
(cd "$output" && sha256sum patch/art/d/stone/*) >"$audit/pack.sha256"
echo "Exported $output"
