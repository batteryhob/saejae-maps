#!/usr/bin/env bash
# Only derive local QA input from the owner's copy. Don't rebake art.
set -euo pipefail
kit=$(cd "$(dirname "$0")/../.." && pwd)
source_project=$(realpath "${1:?imported source project}")
test -s "$source_project/maps/d.tscn"
scratch=$(mktemp -d)
trap 'rm -rf -- "$scratch"' EXIT
mkdir "$scratch/project" "$scratch/home" "$scratch/field"
cp -R "$source_project/." "$scratch/project/"
export HOME="$scratch/home" TMPDIR="$scratch/home" FIELD="$scratch/field"
export XDG_CACHE_HOME="$HOME/cache" XDG_DATA_HOME="$HOME/data" XDG_CONFIG_HOME="$HOME/config"
godot --headless --path "$scratch/project" --script "$kit/design/read_map.gd"
mkdir -p "$kit/design/field"
for item in terrain.bin routes.json; do
  test -s "$FIELD/$item"
  if test -e "$kit/design/field/$item"; then
    cmp "$FIELD/$item" "$kit/design/field/$item"
  else
    cp "$FIELD/$item" "$kit/design/field/"
  fi
done
