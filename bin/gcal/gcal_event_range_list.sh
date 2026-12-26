#!/usr/bin/env bash
# Google Calendarの、指定日から指定日数分の予定一覧を取得する(読み取り専用)。
# date,start,end,last_date,title,location,description,reminders,repeats,id を開始順に json または tsv で stdout へ出力する。
# reminders は何時間何分前(HH:MM)のコンマ区切り、default、none のどれか。repeats は繰り返しの1回分なら yes。
# 終日の予定は start と end が空。last_date は予定が終わる日(その日を含む)。
# 指定日より前に始まって続いている予定も含む。取り消し済み(cancelled)の予定は除外する。
set -euo pipefail

SCRIPT=$(basename "${BASH_SOURCE[0]}")
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

if [ "$#" -ne 3 ] || ! [[ "$2" =~ ^[1-9][0-9]{0,2}$ ]] || { [ "$3" != "json" ] && [ "$3" != "tsv" ]; }; then
  echo "$SCRIPT: Invalid arguments" >&2
  echo "usage: $SCRIPT <from_date> <days> (json|tsv)" >&2
  echo "  from_date: TODAY, TOMORROW, または YYYY-MM-DD  days: 1-999" >&2
  echo "example: $SCRIPT TODAY 30 tsv" >&2
  awk 'NR==1{next} /^#/{sub(/^# ?/,""); print; next} {exit}' "${BASH_SOURCE[0]}" >&2
  exit 1
fi

ENV_FILE="${GCAL_ENV_FILE:-$SCRIPT_DIR/.env}"
if [ ! -f "$ENV_FILE" ]; then
  echo "$SCRIPT: $ENV_FILE not found. Copy $SCRIPT_DIR/.env.template to $ENV_FILE and fill it in." >&2
  exit 1
fi
set -a
# shellcheck disable=SC1090
source "$ENV_FILE"
set +a

exec python3 "$SCRIPT_DIR/gcal_event_range_list.py" "$@"
