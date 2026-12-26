#!/usr/bin/env bash
# Decode standard (correctly padded) base64 text from stdin, one line in,
# one line out, writing the raw decoded bytes.
# Pairs with base64_encode.sh for round-trip checks, e.g.:
#   echo ankeraso | base64_encode.sh | base64_decode.sh
# For base64 that may be missing its '=' padding (e.g. pulled out of
# someone else's config file), use base64_decode_lenient.sh instead.
set -euo pipefail

SCRIPT_NAME="$(basename "${BASH_SOURCE[0]}")"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

usage() {
  echo "$SCRIPT_NAME: $1" >&2
  echo "usage: $SCRIPT_NAME" >&2
  echo "example: echo ankeraso | base64_encode.sh | $SCRIPT_NAME" >&2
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

exec python3 "$SCRIPT_DIR/base64_decode.py"
