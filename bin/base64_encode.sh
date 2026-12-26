#!/usr/bin/env bash
# Encode text from stdin to base64, one line in, one line out.
# Pairs with base64_decode.sh for round-trip checks, e.g.:
#   echo ankeraso | base64_encode.sh | base64_decode.sh
set -euo pipefail

SCRIPT_NAME="$(basename "${BASH_SOURCE[0]}")"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

usage() {
  echo "$SCRIPT_NAME: $1" >&2
  echo "usage: $SCRIPT_NAME" >&2
  echo "example: echo ankeraso | $SCRIPT_NAME" >&2
  awk 'NR==1{next} /^#/{sub(/^# ?/, ""); print; next} {exit}' "${BASH_SOURCE[0]}" >&2
  echo "Next: pipe one string per line on stdin; this script takes no arguments." >&2
}

if [ "$#" -gt 0 ]; then
  usage "Unexpected argument: $1"
  exit 1
fi

if [ -t 0 ]; then
  usage "No input on stdin"
  exit 1
fi

exec python3 "$SCRIPT_DIR/base64_encode.py"
