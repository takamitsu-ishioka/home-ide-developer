#!/bin/bash
# Claude Code のフック（PreCompact = 会話を詰め直す直前、SessionEnd = 会話を閉じるとき）
# から呼ばれ、その会話の対話ログの原本を claude_session_save.sh で保存する。
# フックの入力（JSON）は stdin。claude -p から作られた会話は保存しない。
# 会話を止めないように、失敗しても終了コードは 0。結果は ~/_dialogue_log/_hook.log に書く。
# 利用者が /exit などで閉じたときは、保存中であることと結果を端末に英語で表示する。
set -uo pipefail
BASENAME="$(basename "$0")"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if [ -t 0 ]; then
  { echo "$BASENAME: Expected the hook input (JSON) on stdin"
    echo "usage: $BASENAME < hook_input.json"
    echo "example: echo '{\"session_id\":\"2d1fefaf-f18c-41ad-8f73-4fdf249bb0b7\",\"hook_event_name\":\"PreCompact\"}' | $BASENAME"
    echo; awk 'NR>1 && /^#/{sub(/^# ?/,""); print; next} NR>1{exit}' "$0"; } >&2
  exit 2
fi
log_dir="$HOME/_dialogue_log"; mkdir -p "$log_dir"; log="$log_dir/_hook.log"
input="$(cat)"

# フックには端末が付いていない（/dev/tty は開けない）ので、親をたどって Claude Code の端末を探す
terminal_find() {
  local pid=$$ tty
  while [ "${pid:-0}" -gt 1 ]; do
    tty="$(ps -o tty= -p "$pid" | tr -d ' ')"
    if [ -n "$tty" ] && [ "$tty" != "?" ]; then echo "/dev/$tty"; return; fi
    pid="$(ps -o ppid= -p "$pid" | tr -d ' ')"
  done
}
# 画面が残る場面（PreCompact、/clear など）では表示を崩すので、閉じるときだけ表示する
terminal=""
if [[ "$input" =~ \"reason\"[[:space:]]*:[[:space:]]*\"prompt_input_exit\" ]]; then terminal="$(terminal_find)"; fi
show() { if [ -n "$terminal" ]; then printf '%s\r\n' "$1" 2>/dev/null >"$terminal" || true; fi; }

show "Saving dialogue... (please keep this window open)"
session_id="$(python3 "$SCRIPT_DIR/claude_session_save_hook.py" 2>>"$log" <<<"$input")"
[ -n "$session_id" ] || { show "No dialogue to save."; exit 0; }
if { echo "$(date '+%F %T') $session_id"; "$SCRIPT_DIR/claude_session_save.sh" "$session_id"; } >>"$log" 2>&1
then show "Dialogue saved: ~/_dialogue_log/"
else show "Dialogue NOT saved. Next: see ~/_dialogue_log/_hook.log"; fi
exit 0
