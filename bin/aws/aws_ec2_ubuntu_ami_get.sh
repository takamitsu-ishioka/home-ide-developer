#!/usr/bin/env bash
# Print the ID of the newest official Ubuntu server image (amd64, gp3) for
# one release, published by Canonical (owner 099720109477). Read only.
set -euo pipefail

SCRIPT_NAME="$(basename "${BASH_SOURCE[0]}")"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

usage() {
  echo "$SCRIPT_NAME: $1" >&2
  echo "usage: $SCRIPT_NAME <release YY.MM>" >&2
  echo "example: $SCRIPT_NAME 24.04" >&2
  awk 'NR==1{next} /^#/{sub(/^# ?/, ""); print; next} {exit}' "${BASH_SOURCE[0]}" >&2
  exit 2
}

[ "$#" -eq 1 ] || usage "Wrong number of arguments"
[[ "$1" =~ ^[0-9]{2}\.[0-9]{2}$ ]] || usage "Bad release: $1"

read -r ami name < <("$SCRIPT_DIR/aws_cli_run.sh" ec2 describe-images --owners 099720109477 \
  --filters "Name=name,Values=ubuntu/images/hvm-ssd-gp3/ubuntu-*-$1-amd64-server-*" "Name=state,Values=available" \
  --query 'sort_by(Images,&CreationDate)[-1].[ImageId,Name]' --output text)
[ -n "$ami" ] && [ "$ami" != "None" ] || { echo "$SCRIPT_NAME: no image found for Ubuntu $1." >&2; exit 1; }
echo "$SCRIPT_NAME: $name" >&2
echo "$ami"
