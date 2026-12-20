#!/usr/bin/env bash
# Send the plain text on stdin as one e-mail through the SMTP relay in .env.
# <from> and <to> are one address each: user@example.com or 'Name <user@example.com>'.
# <in_reply_to> is the Message-ID of the mail you answer, or NEW.
# Prints the relay, addresses, subject and text on stderr before sending, always.
# --dry-run sends nothing and does not need .env; --confirm asks before sending.
# Output: one TSV line: sent_at, message_id, from, to, subject.
# Exit code: 0 sent (or dry run), 1 not sent.
set -euo pipefail

SCRIPT_NAME="$(basename "${BASH_SOURCE[0]}")"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ENV_FILE="$SCRIPT_DIR/.env"

usage() {
  echo "$SCRIPT_NAME: $1" >&2
  echo "usage: $SCRIPT_NAME <from> <to> <subject> <in_reply_to|NEW> [--dry-run] [--confirm] < text" >&2
  echo "example: $SCRIPT_NAME 'Taro Nippon <taro@example.com>' list@example.org 'Hello' NEW --confirm < body.txt" >&2
  awk 'NR==1{next} /^#/{sub(/^# ?/, ""); print; next} {exit}' "${BASH_SOURCE[0]}" >&2
  echo "Next: fix the arguments and try --dry-run first." >&2
}

mode="apply"
confirm="no-confirm"
args=()
for arg in "$@"; do
  case "$arg" in
    --dry-run) mode="dry-run" ;;
    --confirm) confirm="confirm" ;;
    --*) usage "Unknown option: $arg"; exit 1 ;;
    *) args+=("$arg") ;;
  esac
done
if [ "${#args[@]}" -ne 4 ]; then
  usage "Wrong number of arguments"
  exit 1
fi
for arg in "${args[@]}"; do
  if [ -z "$arg" ]; then usage "Arguments must not be empty"; exit 1; fi
done
if [ -t 0 ]; then
  usage "No message text on stdin"
  exit 1
fi

if [ "$mode" = "apply" ]; then
  if [ ! -f "$ENV_FILE" ]; then
    echo "$SCRIPT_NAME: $ENV_FILE not found." >&2
    echo "Next: copy .env.template to .env, edit it by hand, and chmod 600 it." >&2
    exit 1
  fi
  env_mode="$(stat -c '%a' "$ENV_FILE")"
  if [ "$env_mode" != "600" ]; then
    echo "$SCRIPT_NAME: $ENV_FILE must have mode 600; actual mode is $env_mode." >&2
    echo "Next: run chmod 600 $ENV_FILE and retry." >&2
    exit 1
  fi
  unset SMTP_HOST SMTP_PORT SMTP_USER SMTP_PASSWORD
  set -a
  # shellcheck disable=SC1090
  source "$ENV_FILE"
  set +a
  for name in SMTP_HOST SMTP_PORT SMTP_USER SMTP_PASSWORD; do
    if [ -z "${!name-}" ]; then
      echo "$SCRIPT_NAME: $name is missing or empty in $ENV_FILE." >&2
      echo "Next: edit $ENV_FILE and retry." >&2
      exit 1
    fi
  done
fi

exec python3 -I "$SCRIPT_DIR/smtp_message_send.py" "${args[@]}" "$mode" "$confirm"
