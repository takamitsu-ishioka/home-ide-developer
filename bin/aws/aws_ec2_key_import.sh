#!/usr/bin/env bash
# Register an SSH public key (stdin, one line "ssh-rsa AAAA..." or
# "ssh-ed25519 AAAA...") as an EC2 key pair, so new instances accept it.
# Idempotent: if a key pair with the name exists, nothing is changed.
# Only the public key is sent; derive it with: ssh-keygen -y -f <private key>
set -euo pipefail

SCRIPT_NAME="$(basename "${BASH_SOURCE[0]}")"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
AWS="$SCRIPT_DIR/aws_cli_run.sh"

usage() {
  echo "$SCRIPT_NAME: $1" >&2
  echo "usage: $SCRIPT_NAME <key_name> [--dry-run] < public_key" >&2
  echo "example: ssh-keygen -y -f ~/.ssh/id_rsa_example | $SCRIPT_NAME example_key --dry-run" >&2
  awk 'NR==1{next} /^#/{sub(/^# ?/, ""); print; next} {exit}' "${BASH_SOURCE[0]}" >&2
  exit 2
}

[ "$#" -ge 1 ] && [ "$#" -le 2 ] || usage "Wrong number of arguments"
NAME="$1"; DRY_RUN=0
if [ "$#" -eq 2 ]; then [ "$2" = "--dry-run" ] || usage "Unknown option: $2"; DRY_RUN=1; fi
PUB="$(cat)"
[[ "$PUB" =~ ^ssh-(rsa|ed25519)\ [A-Za-z0-9+/=]+ ]] || usage "stdin is not one SSH public key line"

echo "== $SCRIPT_NAME" >&2
echo "   key pair: $NAME ($(echo "$PUB" | cut -d' ' -f1))" >&2

if "$AWS" ec2 describe-key-pairs --key-names "$NAME" >/dev/null 2>&1; then
  echo "$SCRIPT_NAME: key pair $NAME already exists, nothing to do." >&2
  echo "$NAME"; exit 0
fi
if [ "$DRY_RUN" -eq 1 ]; then
  echo "$SCRIPT_NAME: dry run, would import $NAME. Next: run without --dry-run." >&2
  exit 0
fi
TMP="$(mktemp)"; trap 'rm -f "$TMP"' EXIT   # a public key: not a secret
printf '%s\n' "$PUB" > "$TMP"
"$AWS" ec2 import-key-pair --key-name "$NAME" --public-key-material "fileb://$TMP" >/dev/null
echo "$NAME"
echo "$SCRIPT_NAME: imported $NAME. Next: pass it to aws_ec2_instance_create.sh." >&2
