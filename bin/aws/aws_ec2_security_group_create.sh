#!/usr/bin/env bash
# Create an empty security group in a VPC and print its ID. Idempotent: if a
# group with the name already exists in the VPC, print its ID instead.
# Add rules with aws_ec2_ingress_allow.sh.
set -euo pipefail

SCRIPT_NAME="$(basename "${BASH_SOURCE[0]}")"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
AWS="$SCRIPT_DIR/aws_cli_run.sh"

usage() {
  echo "$SCRIPT_NAME: $1" >&2
  echo "usage: $SCRIPT_NAME <vpc_id> <group_name> <description> [--dry-run]" >&2
  echo "example: $SCRIPT_NAME vpc-0123abcd web-mail 'Web and mail server' --dry-run" >&2
  awk 'NR==1{next} /^#/{sub(/^# ?/, ""); print; next} {exit}' "${BASH_SOURCE[0]}" >&2
  exit 2
}

[ "$#" -ge 3 ] && [ "$#" -le 4 ] || usage "Wrong number of arguments"
VPC="$1"; NAME="$2"; DESC="$3"; DRY_RUN=0
if [ "$#" -eq 4 ]; then [ "$4" = "--dry-run" ] || usage "Unknown option: $4"; DRY_RUN=1; fi

echo "== $SCRIPT_NAME" >&2
echo "   vpc: $VPC  group: $NAME  ($DESC)" >&2

id="$("$AWS" ec2 describe-security-groups --filters "Name=vpc-id,Values=$VPC" "Name=group-name,Values=$NAME" \
  --query 'SecurityGroups[0].GroupId' --output text)"
if [ -n "$id" ] && [ "$id" != "None" ]; then
  echo "$SCRIPT_NAME: $NAME already exists." >&2
  echo "$id"; exit 0
fi
if [ "$DRY_RUN" -eq 1 ]; then
  echo "$SCRIPT_NAME: dry run, would create $NAME. Next: run without --dry-run." >&2
  echo "sg-DRYRUN"; exit 0
fi
"$AWS" ec2 create-security-group --vpc-id "$VPC" --group-name "$NAME" --description "$DESC" \
  --tag-specifications "ResourceType=security-group,Tags=[{Key=Name,Value=$NAME}]" \
  --query GroupId --output text
echo "$SCRIPT_NAME: created. Next: add rules with aws_ec2_ingress_allow.sh." >&2
