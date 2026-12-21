#!/usr/bin/env bash
# Give an instance a fixed public IPv4 (Elastic IP) and print the address.
# The Elastic IP carries the same Name tag as the instance. Idempotent: an
# Elastic IP with that Name is reused, and nothing changes if it is already
# attached to the instance. A fixed IPv4 costs money while it exists, even
# after the instance is gone: release it when the instance is terminated.
set -euo pipefail

SCRIPT_NAME="$(basename "${BASH_SOURCE[0]}")"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
AWS="$SCRIPT_DIR/aws_cli_run.sh"

usage() {
  echo "$SCRIPT_NAME: $1" >&2
  echo "usage: $SCRIPT_NAME <instance_name> [--dry-run]" >&2
  echo "example: $SCRIPT_NAME web1 --dry-run" >&2
  awk 'NR==1{next} /^#/{sub(/^# ?/, ""); print; next} {exit}' "${BASH_SOURCE[0]}" >&2
  exit 2
}

[ "$#" -ge 1 ] && [ "$#" -le 2 ] || usage "Wrong number of arguments"
NAME="$1"; DRY_RUN=0
if [ "$#" -eq 2 ]; then [ "$2" = "--dry-run" ] || usage "Unknown option: $2"; DRY_RUN=1; fi

iid="$("$AWS" ec2 describe-instances --filters "Name=tag:Name,Values=$NAME" \
  "Name=instance-state-name,Values=pending,running,stopping,stopped" \
  --query 'Reservations[0].Instances[0].InstanceId' --output text)"
[ "$iid" != "None" ] || { echo "$SCRIPT_NAME: no instance named $NAME. Next: create it with aws_ec2_instance_create.sh." >&2; exit 1; }

read -r alloc ip assoc_iid <<<"$("$AWS" ec2 describe-addresses --filters "Name=tag:Name,Values=$NAME" \
  --query 'Addresses[0].[AllocationId,PublicIp,InstanceId]' --output text)"
[ "$alloc" = "None" ] && ip=""

echo "== $SCRIPT_NAME" >&2
echo "   instance: $NAME ($iid)  elastic ip: ${ip:-(new)}" >&2
if [ "$alloc" != "None" ] && [ "$assoc_iid" = "$iid" ]; then
  echo "$SCRIPT_NAME: already attached." >&2; echo "$ip"; exit 0
fi
if [ "$DRY_RUN" -eq 1 ]; then
  echo "$SCRIPT_NAME: dry run, nothing changed." >&2; exit 0
fi
if [ "$alloc" = "None" ]; then
  read -r alloc ip <<<"$("$AWS" ec2 allocate-address --domain vpc \
    --tag-specifications "ResourceType=elastic-ip,Tags=[{Key=Name,Value=$NAME}]" \
    --query '[AllocationId,PublicIp]' --output text)"
  echo "$SCRIPT_NAME: allocated $ip." >&2
fi
"$AWS" ec2 wait instance-running --instance-ids "$iid"
"$AWS" ec2 associate-address --allocation-id "$alloc" --instance-id "$iid" >/dev/null
echo "$SCRIPT_NAME: attached $ip to $NAME. Next: point a DNS name at it with aws_route53_record_upsert.sh." >&2
echo "$ip"
