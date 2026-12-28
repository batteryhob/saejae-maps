set -eu
project=$(realpath "$1")
cd "$(dirname "$0")/.."
export FIELD=$PWD/design/field TARGET=$PWD/patch/art/d/site
mkdir -p "$FIELD" "$TARGET"
godot --headless --path "$project" --script "$PWD/design/read_map.gd"
python3 -B design/plan.py
python3 -B design/river.py
python3 -B design/upland.py
godot --headless --path "$project" --script "$PWD/design/bake.gd"
