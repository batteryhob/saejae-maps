#!/bin/bash
# Called after check.py. All reports go under the external output folder.
set -eu
game=$(realpath "$1")
out=$(realpath "$2")
tools=$(cd "$(dirname "$0")" && pwd)
cd "$out"
python3 - <<'PY'
import json
from pathlib import Path
indices = range(7475,7516)
samples = [x for x in map(json.loads, Path("i-edge.jsonl").open())
           if x["reach"]=="i_s2" and x["bank"]=="right" and x["i"] in indices]
assert [s["i"] for s in samples] == list(indices), "Re-select the outlet profile after terrain changes."
Path("outlet.json").write_text(json.dumps(samples))
PY
for script in rocks inlets
do
  godot --headless --path "$game" --script "$tools/$script.gd" -- "$out" > "$script.log" 2>&1
  if grep -F 'ERROR:' "$script.log"; then exit 1; fi
done
python3 "$tools/inlets.py" "$game" "$out"
