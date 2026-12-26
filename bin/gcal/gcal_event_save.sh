#!/usr/bin/env bash
# Google Calendarの予定を1件、新規作成または変更する(副作用あり)。日時はローカルタイム(Asia/Tokyo)。
# 内容はstdinのJSON。event_idがNEWなら新規作成、それ以外はその予定の、JSONに書いた項目だけを変える。
#   title, location, description: 文字列(空文字で消える)
#   date, last_date: YYYY-MM-DD。last_dateは終わる日(その日を含む)
#   start, end: HH:MM。両方とも空文字なら終日。endの00:00はlast_dateの終わり(24時)を指す
#   reminder: 何時間何分前に通知するか(HH:MM)、またはnone
# date, last_date, start, endは4つ一組。新規作成ではこの4つとtitle, reminderが必須。
# 繰り返しの予定のうち1回分のidを渡すと、その回だけが変わる。
# 成功すると予定のidをstdoutへ出力する。
set -euo pipefail

SCRIPT=$(basename "${BASH_SOURCE[0]}")
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

if [ "$#" -lt 1 ] || [ "$#" -gt 2 ] || [[ "$1" == -* ]] || { [ "$#" -eq 2 ] && [ "$2" != "--dry-run" ]; }; then
  echo "$SCRIPT: Invalid arguments" >&2
  echo "usage: $SCRIPT (NEW|<event_id>) [--dry-run] < event.json" >&2
  echo "example: echo '{\"title\":\"歯医者\"}' | $SCRIPT jsi2rum5ph3kc5shmcrren57vc --dry-run" >&2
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

exec python3 "$SCRIPT_DIR/gcal_event_save.py" "$@"
