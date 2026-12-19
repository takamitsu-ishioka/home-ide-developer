#!/bin/bash
# List the stored PLATON dialogues, newest first: date, title, number of
# messages, contained_in (a newer, longer version that holds at least 80% of
# the same messages, compared by how each begins), zip, summary. Reads replay.json; uses no AI.
set -euo pipefail
B="$(basename "$0")"; D="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
usage() {
  { echo "$B: $1"; echo "usage: $B <store_dir> <tsv|json>"
    echo "example: $B ~/projects/survival-strategy/_platon_zips tsv"
    echo; awk 'NR>1 && /^#/{sub(/^# ?/,""); print; next} NR>1{exit}' "$0"; } >&2
  exit 1
}
[ "$#" -eq 2 ] || usage "Wrong number of arguments"
[ -d "$1" ] || usage "No such folder: $1"
case "$2" in tsv|json) ;; *) usage "Unknown format: $2";; esac
exec python3 -I "$D/platon_zip_read.py" list "$@"
