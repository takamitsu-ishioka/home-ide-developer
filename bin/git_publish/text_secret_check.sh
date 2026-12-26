#!/usr/bin/env bash
# Find text on stdin that should not be published: keys, tokens, passwords, mail and IP addresses, phone numbers,
# home folders, and the words listed in <words_file>. stdout: line number, kind, what was found (secrets partly hidden).
# <words_file>: "ng<TAB>word" to look for, "ok<TAB>text" for a mail address and the like that may be shown.
# It cannot tell whether the content itself may be published. A person decides that after reading.
# Exit code: 0 nothing found, 2 something found, 1 error.
set -euo pipefail
NAME="$(basename "$0")"; HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
usage() {
  { echo "$NAME: $1"; echo "usage: $NAME <words_file> (tsv|json)"; echo "example: $NAME $HERE/_secret_words.tsv tsv < article.md"
    awk 'NR>1 && /^#/{sub(/^# ?/,""); print; next} NR>1{exit}' "$0"; } >&2
  exit 1
}
[ "$#" -eq 2 ] || usage "Wrong number of arguments"
[ -f "$1" ] || usage "No such file: $1 (copy secret_words.tsv.template)"
case "$2" in tsv|json) ;; *) usage "Not tsv or json: $2" ;; esac
[ ! -t 0 ] || usage "Give the text on stdin"
python3 "$HERE/text_secret_check.py" "$1" "$2"
