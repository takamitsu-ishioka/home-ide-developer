#!/usr/bin/env bash
# Launch one EC2 instance and print its ID. The Name tag identifies it:
# if a non-terminated instance with the name exists, print its ID instead
# (idempotent). The root disk is gp3 and is deleted with the instance;
# instance metadata requires IMDSv2; a temporary public IPv4 is attached.
# Starting an instance costs money from this moment on.
set -euo pipefail

SCRIPT_NAME="$(basename "${BASH_SOURCE[0]}")"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
AWS="$SCRIPT_DIR/aws_cli_run.sh"

usage() {
  echo "$SCRIPT_NAME: $1" >&2
  echo "usage: $SCRIPT_NAME <name> <instance_type> <ami_id> <subnet_id> <security_group_id> <key_name> <disk_gb> [--dry-run] [--confirm]" >&2
  echo "example: $SCRIPT_NAME web1 t3a.small ami-0123abcd subnet-0123abcd sg-0123abcd my_key 30 --dry-run" >&2
  awk 'NR==1{next} /^#/{sub(/^# ?/, ""); print; next} {exit}' "${BASH_SOURCE[0]}" >&2
  exit 2
}

args=(); DRY_RUN=0; CONFIRM=0
for a in "$@"; do
  case "$a" in
    --dry-run) DRY_RUN=1 ;;
    --confirm) CONFIRM=1 ;;
    --*) usage "Unknown option: $a" ;;
    *) args+=("$a") ;;
  esac
done
[ "${#args[@]}" -eq 7 ] || usage "Wrong number of arguments"
NAME="${args[0]}"; TYPE="${args[1]}"; AMI="${args[2]}"; SUBNET="${args[3]}"; SG="${args[4]}"; KEY="${args[5]}"; DISK="${args[6]}"
[[ "$DISK" =~ ^[0-9]+$ ]] || usage "Bad disk size: $DISK"

echo "== $SCRIPT_NAME" >&2
echo "   name: $NAME  type: $TYPE  image: $AMI" >&2
echo "   subnet: $SUBNET  security group: $SG  key pair: $KEY  disk: ${DISK} GB gp3" >&2

id="$("$AWS" ec2 describe-instances --filters "Name=tag:Name,Values=$NAME" \
  "Name=instance-state-name,Values=pending,running,stopping,stopped" \
  --query 'Reservations[0].Instances[0].InstanceId' --output text)"
if [ -n "$id" ] && [ "$id" != "None" ]; then
  echo "$SCRIPT_NAME: $NAME already exists." >&2
  echo "$id"; exit 0
fi

# the root device name of the image (Ubuntu: /dev/sda1)
ROOT="$("$AWS" ec2 describe-images --image-ids "$AMI" --query 'Images[0].RootDeviceName' --output text)"
if [ "$DRY_RUN" -eq 1 ]; then
  # AWS answers a successful dry run with the error DryRunOperation
  out="$("$AWS" ec2 run-instances --dry-run --image-id "$AMI" --instance-type "$TYPE" --subnet-id "$SUBNET" \
    --security-group-ids "$SG" --key-name "$KEY" --associate-public-ip-address \
    --block-device-mappings "DeviceName=$ROOT,Ebs={VolumeSize=$DISK,VolumeType=gp3,DeleteOnTermination=true}" \
    --metadata-options HttpTokens=required,HttpEndpoint=enabled \
    --tag-specifications "ResourceType=instance,Tags=[{Key=Name,Value=$NAME}]" "ResourceType=volume,Tags=[{Key=Name,Value=$NAME}]" 2>&1 || true)"
  if echo "$out" | grep -q DryRunOperation; then
    echo "$SCRIPT_NAME: dry run passed (AWS says the request would succeed). Nothing launched." >&2
    exit 0
  fi
  echo "$out" >&2
  echo "$SCRIPT_NAME: dry run failed (permission or parameter)." >&2
  exit 1
fi
if [ "$CONFIRM" -eq 1 ]; then
  read -r -p "Launch $NAME ($TYPE)? Costs start now. [y/N] " ans < /dev/tty
  [ "$ans" = "y" ] || { echo "$SCRIPT_NAME: cancelled, nothing launched." >&2; exit 1; }
fi
"$AWS" ec2 run-instances --image-id "$AMI" --instance-type "$TYPE" --subnet-id "$SUBNET" \
  --security-group-ids "$SG" --key-name "$KEY" --associate-public-ip-address \
  --block-device-mappings "DeviceName=$ROOT,Ebs={VolumeSize=$DISK,VolumeType=gp3,DeleteOnTermination=true}" \
  --metadata-options HttpTokens=required,HttpEndpoint=enabled \
  --tag-specifications "ResourceType=instance,Tags=[{Key=Name,Value=$NAME}]" "ResourceType=volume,Tags=[{Key=Name,Value=$NAME}]" \
  --query 'Instances[0].InstanceId' --output text
echo "$SCRIPT_NAME: launched. Next: aws_cli_run.sh ec2 describe-instances to read its public IP." >&2
