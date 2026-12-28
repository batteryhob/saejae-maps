#!/usr/bin/env bash
set -eu
here=$(cd "$(dirname "$0")" && pwd)
python3 "$here/audit/audit.py" "$1" "$2"
cmp "$here/../audit/groups.csv" "$2/groups.csv"
cmp "$here/../audit/files.csv" "$2/files.csv"
