#!/usr/bin/env bash
# Run one AWS CLI command with the credentials in the .env next to this
# script. The credentials reach only the aws process; ~/.aws is ignored, so
# no other profile can be used by mistake. The other aws_*.sh tools call this.
set -euo pipefail

SCRIPT_NAME="$(basename "${BASH_SOURCE[0]}")"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ENV_FILE="$SCRIPT_DIR/.env"
AWS_BIN="$HOME/.local/bin/aws"

usage() {
  echo "$SCRIPT_NAME: $1" >&2
  echo "usage: $SCRIPT_NAME <aws arguments...>" >&2
  echo "example: $SCRIPT_NAME sts get-caller-identity" >&2
  awk 'NR==1{next} /^#/{sub(/^# ?/, ""); print; next} {exit}' "${BASH_SOURCE[0]}" >&2
  exit 2
}

[ "$#" -ge 1 ] || usage "Too few arguments"
[ -x "$AWS_BIN" ] || { echo "$SCRIPT_NAME: $AWS_BIN not found. Next: install AWS CLI v2 into ~/.local (see README.md)." >&2; exit 1; }
[ -f "$ENV_FILE" ] || { echo "$SCRIPT_NAME: $ENV_FILE not found. Next: cp $SCRIPT_DIR/.env.template $ENV_FILE, fill it in, chmod 600 it." >&2; exit 1; }

env_value() { grep -E "^$1=" "$ENV_FILE" | tail -1 | cut -d= -f2-; }
key_id="$(env_value AWS_ACCESS_KEY_ID)"; secret="$(env_value AWS_SECRET_ACCESS_KEY)"; region="$(env_value AWS_REGION)"
[ -n "$key_id" ] && [ -n "$secret" ] && [ -n "$region" ] \
  || { echo "$SCRIPT_NAME: AWS_ACCESS_KEY_ID, AWS_SECRET_ACCESS_KEY or AWS_REGION is empty in $ENV_FILE. Next: fill it in." >&2; exit 1; }

exec env -u AWS_PROFILE -u AWS_SESSION_TOKEN \
  AWS_CONFIG_FILE=/dev/null AWS_SHARED_CREDENTIALS_FILE=/dev/null \
  AWS_ACCESS_KEY_ID="$key_id" AWS_SECRET_ACCESS_KEY="$secret" AWS_DEFAULT_REGION="$region" \
  AWS_PAGER="" "$AWS_BIN" "$@"
