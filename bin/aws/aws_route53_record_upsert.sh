#!/usr/bin/env bash
# Create or replace one DNS record (A, AAAA, CNAME, TXT) in the Route 53
# hosted zone that the name belongs to, and wait until Route 53 has applied
# it. Idempotent: the same record with the same value changes nothing.
set -euo pipefail

SCRIPT_NAME="$(basename "${BASH_SOURCE[0]}")"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
AWS="$SCRIPT_DIR/aws_cli_run.sh"

usage() {
  echo "$SCRIPT_NAME: $1" >&2
  echo "usage: $SCRIPT_NAME <zone_name> <record_name> <type> <value> <ttl> [--dry-run]" >&2
  echo "example: $SCRIPT_NAME example.com www.example.com A 203.0.113.7 300 --dry-run" >&2
  awk 'NR==1{next} /^#/{sub(/^# ?/, ""); print; next} {exit}' "${BASH_SOURCE[0]}" >&2
  exit 2
}

[ "$#" -ge 5 ] && [ "$#" -le 6 ] || usage "Wrong number of arguments"
ZONE="${1%.}"; RNAME="${2%.}"; TYPE="$3"; VALUE="$4"; TTL="$5"; DRY_RUN=0
if [ "$#" -eq 6 ]; then [ "$6" = "--dry-run" ] || usage "Unknown option: $6"; DRY_RUN=1; fi
[[ "$TYPE" =~ ^(A|AAAA|CNAME|TXT)$ ]] || usage "Bad type: $TYPE"
[[ "$TTL" =~ ^[0-9]+$ ]] || usage "Bad ttl: $TTL"
case "$RNAME" in "$ZONE"|*".$ZONE") ;; *) usage "$RNAME is not in $ZONE" ;; esac

zid="$("$AWS" route53 list-hosted-zones \
  --query "HostedZones[?Name=='$ZONE.'] | [0].Id" --output text)"
[ "$zid" != "None" ] || { echo "$SCRIPT_NAME: no hosted zone $ZONE. Next: check the zone name." >&2; exit 1; }
[ "$TYPE" = "TXT" ] && VALUE="\\\"$VALUE\\\""
current="$("$AWS" route53 list-resource-record-sets --hosted-zone-id "$zid" \
  --query "ResourceRecordSets[?Name=='$RNAME.' && Type=='$TYPE'] | [0].ResourceRecords[0].Value" --output text)"

echo "== $SCRIPT_NAME" >&2
echo "   zone: $ZONE ($zid)  record: $RNAME $TYPE  ttl: $TTL" >&2
echo "   value: ${current/None/(none)} -> $VALUE" >&2
if [ "$current" = "${VALUE//\\/}" ]; then
  echo "$SCRIPT_NAME: already set." >&2; exit 0
fi
if [ "$DRY_RUN" -eq 1 ]; then
  echo "$SCRIPT_NAME: dry run, nothing changed." >&2; exit 0
fi
batch="{\"Changes\":[{\"Action\":\"UPSERT\",\"ResourceRecordSet\":{\"Name\":\"$RNAME.\",\"Type\":\"$TYPE\",\"TTL\":$TTL,\"ResourceRecords\":[{\"Value\":\"$VALUE\"}]}}]}"
cid="$("$AWS" route53 change-resource-record-sets --hosted-zone-id "$zid" --change-batch "$batch" \
  --query 'ChangeInfo.Id' --output text)"
"$AWS" route53 wait resource-record-sets-changed --id "$cid"
echo "$SCRIPT_NAME: set. Next: check it with: dig +short $RNAME $TYPE" >&2
