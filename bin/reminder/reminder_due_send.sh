#!/usr/bin/env bash
# 決まった曜日・時間帯のお知らせを、ntfy でスマホへ送る。cron から数分おきに呼ぶ。
# 規則は _reminders.tsv(git の外。reminders.tsv.template を写して書く)。1 行 1 件で、列は
#   開始 HH:MM、終了 HH:MM、曜日(月=1 … 日=7)、その月の第何回か(1〜5)、文
# 1 日だけ知らせるときは、曜日の列に日付 yyyy-mm-dd、第何回の列に - を書く。
# 時間帯に入っていて今日まだ送っていないものを、まとめて 1 通で送る。PC の起動が遅れても、
# 時間帯の中なら届き、過ぎていれば送らない。送った記録は _sent.tsv(今日の分だけ)。
# --dry-run: 送らず記録もせず、いま送るはずの文を stdout に出す。
set -euo pipefail

SCRIPT="$(basename "${BASH_SOURCE[0]}")"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
RULES="$SCRIPT_DIR/_reminders.tsv"
SENT="$SCRIPT_DIR/_sent.tsv"

usage() {
  {
    echo "$SCRIPT: $1"
    echo "usage: $SCRIPT <yyyy-mm-dd HH:MM>|now [--dry-run]"
    echo "example: $SCRIPT now"
    echo "example: $SCRIPT '2026-12-21 08:00' --dry-run"
    echo
    awk 'NR==1{next} /^#/{sub(/^# ?/,""); print; next} {exit}' "${BASH_SOURCE[0]}"
  } >&2
}

if [ "$#" -lt 1 ] || [ "$#" -gt 2 ]; then usage "Wrong number of arguments"; exit 1; fi
if [ "$#" -eq 2 ] && [ "$2" != "--dry-run" ]; then usage "Invalid option: $2"; exit 1; fi
if [ "$1" != "now" ] && [ "$#" -ne 2 ]; then usage "A fixed time needs --dry-run"; exit 1; fi
if [ ! -f "$RULES" ]; then usage "$RULES not found"; exit 1; fi

at="$1"
[ "$at" = "now" ] && at="$(date '+%Y-%m-%d %H:%M')"
if [ "$#" -eq 2 ]; then
  python3 "$SCRIPT_DIR/reminder_due_list.py" "$at" "$RULES" /dev/null
  exit 0
fi

due="$(python3 "$SCRIPT_DIR/reminder_due_list.py" "$at" "$RULES" "$SENT")"
[ -n "$due" ] || exit 0
echo "$SCRIPT: sending via ntfy, then recording in $SENT" >&2
"$SCRIPT_DIR/../ntfy/ntfy_notification_send.sh" "$due"
day="${at%% *}"
{
  if [ -f "$SENT" ]; then awk -F'\t' -v d="$day" '$1==d' "$SENT"; fi
  while IFS= read -r line; do printf '%s\t%s\n' "$day" "$line"; done <<< "$due"
} > "$SENT.new"
mv "$SENT.new" "$SENT"
