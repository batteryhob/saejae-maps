#!/bin/bash
set -euo pipefail
out=$(realpath -m "$3")
here=$(cd "$(dirname "$0")" && pwd)
test ! -e "$out"
export D_STYLE=light D_SEASON=spring D_BRUSH=${D_BRUSH:-raw}
for mode in raw art;do
  src=$1
  export CHECK_ART=0
  if [[ $mode == art ]];then src=$2;export CHECK_ART=1;fi
  export HOME=$out/$mode/home TMPDIR=$out/$mode/tmp XDG_CACHE_HOME=$out/$mode/cache XDG_DATA_HOME=$out/$mode/data XDG_CONFIG_HOME=$out/$mode/config
  mkdir -p "$HOME" "$TMPDIR"
  godot --headless --path "$src" --fixed-fps 60 --disable-render-loop --script "$here/states.gd" >"$out/$mode.log" 2>&1 || { grep -EA3 'ERROR|ASSERTIONS' "$out/$mode.log"|head -28;exit 1; }
  grep '^STATE ' "$out/$mode.log" >"$out/$mode.txt"
  grep '^ASSERTIONS' "$out/$mode.log"
  if grep 'ERROR' "$out/$mode.log";then exit 2;fi
done
cmp "$out/raw.txt" "$out/art.txt"
echo SAME
