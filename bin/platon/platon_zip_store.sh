#!/bin/bash
# Copy PLATON zips (zips holding a replay.json) from a working folder into a
# lasting store. The source is never changed. The same content is stored once,
# whatever its name; a different zip with a name already taken gets a suffix.
# Other zips are skipped and named on stderr.
# Writes the path of each newly stored zip to stdout.
set -euo pipefail
B="$(basename "$0")"; D="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
usage() {
  { echo "$B: $1"; echo "usage: $B <source_dir> <store_dir> [--dry-run]"
    echo "example: $B /mnt/c/Temp/chatgpt_platon_files ~/projects/survival-strategy/_platon_zips"
    echo; awk 'NR>1 && /^#/{sub(/^# ?/,""); print; next} NR>1{exit}' "$0"; } >&2
  exit 1
}
[ "$#" -ge 2 ] && [ "$#" -le 3 ] || usage "Wrong number of arguments"
[ "$#" -eq 2 ] || [ "$3" = --dry-run ] || usage "Unknown option: $3"
[ -d "$1" ] || usage "No such folder: $1"
exec python3 -I "$D/platon_zip_store.py" "$@"
