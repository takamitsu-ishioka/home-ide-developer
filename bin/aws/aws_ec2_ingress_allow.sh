#!/usr/bin/env bash
# Allow inbound TCP on one port of a security group, from one source: an
# IPv4 CIDR (e.g. 203.0.113.7/32, 0.0.0.0/0) or another security group
# (sg-...). Idempotent: an existing identical rule is left as it is.
set -euo pipefail

SCRIPT_NAME="$(basename "${BASH_SOURCE[0]}")"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
AWS="$SCRIPT_DIR/aws_cli_run.sh"

usage() {
  echo "$SCRIPT_NAME: $1" >&2
  echo "usage: $SCRIPT_NAME <group_id> <port> <source cidr|sg-id> <description> [--dry-run]" >&2
  echo "example: $SCRIPT_NAME sg-0123abcd 22 203.0.113.7/32 'ssh from home' --dry-run" >&2
  awk 'NR==1{next} /^#/{sub(/^# ?/, ""); print; next} {exit}' "${BASH_SOURCE[0]}" >&2
  exit 2
}

[ "$#" -ge 4 ] && [ "$#" -le 5 ] || usage "Wrong number of arguments"
SG="$1"; PORT="$2"; SRC="$3"; DESC="$4"; DRY_RUN=0
if [ "$#" -eq 5 ]; then [ "$5" = "--dry-run" ] || usage "Unknown option: $5"; DRY_RUN=1; fi
[[ "$PORT" =~ ^[0-9]+$ ]] || usage "Bad port: $PORT"
if [[ "$SRC" =~ ^sg- ]]; then
  PERM="[{\"IpProtocol\":\"tcp\",\"FromPort\":$PORT,\"ToPort\":$PORT,\"UserIdGroupPairs\":[{\"GroupId\":\"$SRC\",\"Description\":\"$DESC\"}]}]"
elif [[ "$SRC" =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+/[0-9]+$ ]]; then
  PERM="[{\"IpProtocol\":\"tcp\",\"FromPort\":$PORT,\"ToPort\":$PORT,\"IpRanges\":[{\"CidrIp\":\"$SRC\",\"Description\":\"$DESC\"}]}]"
else
  usage "Bad source: $SRC"
fi

echo "$SCRIPT_NAME: $SG tcp/$PORT from $SRC ($DESC)" >&2
if [ "$DRY_RUN" -eq 1 ]; then
  echo "$SCRIPT_NAME: dry run, nothing changed." >&2
  exit 0
fi
if out="$("$AWS" ec2 authorize-security-group-ingress --group-id "$SG" --ip-permissions "$PERM" 2>&1)"; then
  echo "$SCRIPT_NAME: added." >&2
elif echo "$out" | grep -q InvalidPermission.Duplicate; then
  echo "$SCRIPT_NAME: already there." >&2
else
  echo "$out" >&2; exit 1
fi
