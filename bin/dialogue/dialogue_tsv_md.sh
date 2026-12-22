#!/bin/bash
# Make the readable Markdown of a dialogue from its original (TSV on stdin:
# timestamp <TAB> session_id <TAB> User|AI <TAB> text, as claude_session_to_tsv.sh
# writes it). Each utterance gets a heading "## 私： <local time>" or
# "## <ai_name>: <local time>", then the text with \n, \t and \\ turned back.
# The Markdown is secondary data: it can be made again from the TSV.
set -euo pipefail
B="$(basename "$0")"; D="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
usage() {
  { echo "$B: $1"; echo "usage: $B <ai_name> < dialogue.tsv > dialogue.md"
    echo "example: $B Claude < 2026-12-22_06-28-33_2d1fefaf.tsv > 2026-12-22_06-28-33.md"
    echo; awk 'NR>1 && /^#/{sub(/^# ?/,""); print; next} NR>1{exit}' "$0"; } >&2
  exit 2
}
[ "$#" -eq 1 ] || usage "Wrong number of arguments"
[ -n "$1" ] || usage "The AI name is empty"
exec python3 -I "$D/dialogue_tsv_md.py" "$1"
