#!/usr/bin/env bash
# Generate one random password per login name read from stdin.
# <length> is the number of characters in each generated password.
# Output is "<login name><spaces><password>" per input line, with the
# password column aligned to the longest login name (padded with 0x20).
set -euo pipefail

SCRIPT_NAME="$(basename "${BASH_SOURCE[0]}")"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

usage() {
  echo "$SCRIPT_NAME: $1" >&2
  echo "usage: $SCRIPT_NAME <length>" >&2
  echo "example: printf 'ishioka\\nkisaburo\\n' | $SCRIPT_NAME 20" >&2
  awk 'NR==1{next} /^#/{sub(/^# ?/, ""); print; next} {exit}' "${BASH_SOURCE[0]}" >&2
  echo "Next: pipe one login name per line on stdin." >&2
}

if [ "$#" -ne 1 ]; then
  usage "Wrong number of arguments"
  exit 1
fi

length="$1"
if [[ ! "$length" =~ ^[0-9]+$ ]] || [ "$length" -eq 0 ]; then
  usage "Length must be a positive integer: $length"
  exit 1
fi

if [ -t 0 ]; then
  usage "No input on stdin"
  exit 1
fi

exec python3 "$SCRIPT_DIR/password_random_generate.py" "$length"
