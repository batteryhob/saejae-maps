#!/usr/bin/env bash
# A complete imported project is copied to an ephemeral folder. Godot cannot
# write caches to the source project. No renderer or playback is started.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
export OPENBLAS_NUM_THREADS=1 OMP_NUM_THREADS=1
python3 -B "$here/check.py" "$@"
