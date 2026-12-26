#!/usr/bin/env bash
# Decode base64 strings from stdin, one per line, auto-padding short '='.
# Each output line is the Python repr() of the decoded bytes, so arbitrary
# (even non-UTF8) byte content stays readable on exactly one line.
set -euo pipefail

SCRIPT_NAME="$(basename "${BASH_SOURCE[0]}")"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

usage() {
  echo "$SCRIPT_NAME: $1" >&2
  echo "usage: $SCRIPT_NAME" >&2
  echo "example: echo 'dhYnFrYW1lZj' | $SCRIPT_NAME" >&2
  echo "example: grep '^Password=' denshin8.ini | cut -d= -f2- | $SCRIPT_NAME" >&2
  awk 'NR==1{next} /^#/{sub(/^# ?/, ""); print; next} {exit}' "${BASH_SOURCE[0]}" >&2
  echo "Next: pipe one base64 token per line on stdin; this script takes no arguments." >&2
}

if [ "$#" -gt 0 ]; then
  usage "Unexpected argument: $1"
  exit 1
fi

if [ -t 0 ]; then
  usage "No input on stdin"
  exit 1
fi

exec python3 "$SCRIPT_DIR/base64_decode_lenient.py"
