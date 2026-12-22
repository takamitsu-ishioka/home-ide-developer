#!/bin/bash
# Turn a Claude Code session (jsonl) into the dialogue log original (stdout):
# one line per utterance, timestamp <TAB> session_id <TAB> User|AI <TAB> text.
# Only what the human and Claude showed each other (no thinking, tool calls or
# tool results). Newlines in the text are written as \n, tabs as \t and a
# backslash as \\, so grep finds every utterance whole.
# Accepts an exact session_id, or a regex matched against session titles
# (must match exactly one session; see claude_session_list.sh).
# The output contains personal information: keep it out of git.
set -euo pipefail

BASENAME="$(basename "$0")"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

usage() {
  {
    echo "$BASENAME: $1"
    echo "usage: $BASENAME <session_id>|<title_regex>"
    echo "example: $BASENAME 501c69e7-ffc3-497d-87f2-1ccd397242ab"
    echo
    awk 'NR>1 && /^#/{sub(/^# ?/,""); print; next} NR>1{exit}' "$0"
  } >&2
}

if [ "$#" -ne 1 ]; then
  usage "Expected exactly one argument"
  exit 1
fi

exec python3 "$SCRIPT_DIR/claude_session_to_tsv.py" "$1"
