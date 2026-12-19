#!/bin/bash
# Search every stored PLATON dialogue for a word (plain text, case ignored).
# One record per message found: date, title, message number, speaker, the text
# around the word, zip. Uses no AI. Exit code 1 when nothing is found.
set -euo pipefail
B="$(basename "$0")"; D="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
usage() {
  { echo "$B: $1"; echo "usage: $B <store_dir> <word> <tsv|json>"
    echo "example: $B ~/projects/survival-strategy/_platon_zips GhostNet tsv"
    echo; awk 'NR>1 && /^#/{sub(/^# ?/,""); print; next} NR>1{exit}' "$0"; } >&2
  exit 2
}
[ "$#" -eq 3 ] || usage "Wrong number of arguments"
[ -d "$1" ] || usage "No such folder: $1"
[ -n "$2" ] || usage "The word is empty"
case "$3" in tsv|json) ;; *) usage "Unknown format: $3";; esac
exec python3 -I "$D/platon_zip_read.py" search "$@"
