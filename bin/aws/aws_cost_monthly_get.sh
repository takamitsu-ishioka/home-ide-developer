#!/usr/bin/env bash
# Print the actual AWS cost per month and per service (Cost Explorer,
# unblended cost) for the months from <start> to <end>, inclusive.
# Read only. Each run is one Cost Explorer request (about 0.01 USD).
# Output columns (tsv): month, service, amount, unit. Sorted by month, then amount.
set -euo pipefail

SCRIPT_NAME="$(basename "${BASH_SOURCE[0]}")"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

usage() {
  echo "$SCRIPT_NAME: $1" >&2
  echo "usage: $SCRIPT_NAME <start YYYY-MM> <end YYYY-MM> <tsv|json>" >&2
  echo "example: $SCRIPT_NAME 2026-09 2026-11 tsv" >&2
  awk 'NR==1{next} /^#/{sub(/^# ?/, ""); print; next} {exit}' "${BASH_SOURCE[0]}" >&2
  exit 2
}

[ "$#" -eq 3 ] || usage "Wrong number of arguments"
START="$1"; END="$2"; FORMAT="$3"
[[ "$START" =~ ^[0-9]{4}-[0-9]{2}$ ]] || usage "Bad start month: $START"
[[ "$END" =~ ^[0-9]{4}-[0-9]{2}$ ]] || usage "Bad end month: $END"
case "$FORMAT" in tsv|json) ;; *) usage "Unknown format: $FORMAT";; esac

# Cost Explorer takes [Start, End) in days: the first day of <start> to the first day after <end>
END_EXCLUSIVE="$(date -d "$END-01 +1 month" +%Y-%m-%d)"

"$SCRIPT_DIR/aws_cli_run.sh" ce get-cost-and-usage --region us-east-1 \
  --time-period "Start=$START-01,End=$END_EXCLUSIVE" \
  --granularity MONTHLY --metrics UnblendedCost \
  --group-by Type=DIMENSION,Key=SERVICE --output json \
  | python3 "$SCRIPT_DIR/aws_cost_monthly_get.py" "$FORMAT"

echo "$SCRIPT_NAME: done. Next: compare months, or sum a service with awk." >&2
