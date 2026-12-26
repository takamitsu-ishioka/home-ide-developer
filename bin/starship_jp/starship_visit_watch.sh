#!/usr/bin/env bash
# Tell the phone, through ntfy, when a person seems to have visited www.starship.jp. Meant to run every minute from cron.
# Reads only the new part of the access log over ssh; the server sends nothing and holds no key for this.
# send:   send one notification for the visits since the last run, then record them.
# record: record them without a notification. Use it once, before the first "send".
# Files next to this script, outside git because they hold addresses:
#   _visits.tsv        every visit: time, address, host name, domestic|unknown|robot, number of files read
#   _visit_ignore.tsv  addresses not to report, one a line (home). Write it by hand
#   _visit_offset      how far the log has been read
#   _visit.lock        keeps two runs apart
# The notification has the time, the name of the line, and whether it is the first visit; never the address.
# --dry-run: show the notification on stdout; send and record nothing.
set -euo pipefail

SCRIPT_NAME="$(basename "${BASH_SOURCE[0]}")"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SSH_HOST="starship-jp"
LOG="/var/log/apache2/www.starship.jp-access_log"
NTFY_SEND="$SCRIPT_DIR/../ntfy/ntfy_notification_send.sh"
VISITS="$SCRIPT_DIR/_visits.tsv"
IGNORE="$SCRIPT_DIR/_visit_ignore.tsv"
OFFSET="$SCRIPT_DIR/_visit_offset"

usage() {
  {
    echo "$SCRIPT_NAME: $1"
    echo "usage: $SCRIPT_NAME (send|record) [--dry-run]"
    echo "example: $SCRIPT_NAME send --dry-run"
    awk 'NR==1{next} /^#/{sub(/^# ?/, ""); print; next} {exit}' "${BASH_SOURCE[0]}"
  } >&2
  exit 1
}
[ "$#" -ge 1 ] && [ "$#" -le 2 ] || usage "Wrong number of arguments"
case "$1" in send|record) mode="$1" ;; *) usage "Not send or record: $1" ;; esac
dry_run=false
if [ "$#" -eq 2 ]; then [ "$2" = "--dry-run" ] || usage "Unknown option: $2"; dry_run=true; fi
[ -f "$IGNORE" ] || usage "$IGNORE not found (may be empty)"
[ "$mode" = record ] || [ -f "$OFFSET" ] || usage "Nothing recorded yet. Run: $SCRIPT_NAME record"

work="$(mktemp -d)"; trap 'rm -rf "$work"' EXIT
exec 9>"$SCRIPT_DIR/_visit.lock"
flock -n 9 || { echo "$SCRIPT_NAME: another run is still working; leaving it to that one" >&2; exit 0; }

[ -f "$VISITS" ] && cp "$VISITS" "$work/known" || : > "$work/known"
offset=0; [ -f "$OFFSET" ] && offset="$(<"$OFFSET")"
[[ "$offset" =~ ^[0-9]+$ ]] || { echo "$SCRIPT_NAME: $OFFSET is broken. Next: delete it and run $SCRIPT_NAME record" >&2; exit 1; }

# The first line is where the rest starts: 0 when the log is shorter than before, that is, was started anew.
if ! timeout 45 ssh -o BatchMode=yes -o ConnectTimeout=10 "$SSH_HOST" \
  "size=\$(stat -c %s $LOG) && o=$offset && { [ \$size -ge \$o ] || o=0; } && echo \$o && tail -c +\$((o + 1)) $LOG" < /dev/null > "$work/all"; then
  echo "$(date '+%F %T') $SCRIPT_NAME: could not read the log on $SSH_HOST; the next run tries again" >&2
  exit 1
fi
offset="$(head -1 "$work/all")"
message="$(tail -n +2 "$work/all" | python3 "$SCRIPT_DIR/starship_visit_list.py" "$offset" "$work/known" "$IGNORE" "$(date '+%F %T')" "$work/visits" "$work/offset")"

if $dry_run; then
  printf '%s\n' "${message:-(no visit to report)}"
  echo "$SCRIPT_NAME: dry run; nothing sent or recorded" >&2
  exit 0
fi
if [ "$mode" = send ] && [ -n "$message" ]; then
  echo "$(date '+%F %T') $SCRIPT_NAME: sending" >&2
  printf '%s\n' "$message" | "$NTFY_SEND" --high     # its own sound on the phone
fi
cat "$work/visits" >> "$VISITS"
mv "$work/offset" "$OFFSET"
[ -t 2 ] && echo "$SCRIPT_NAME: done. Next: nothing to do" >&2 || true
