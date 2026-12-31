#!/usr/bin/env bash
# Run vault_send.sh from cron, and tell the author only when something is wrong: not all was sent, or the server
# stopped making its daily copies (its status says STOPPED or FAILED, or the last copy is older than 49 hours).
# <notify_cmd> gets the message on stdin. The message has no file names. A server that has made no copy yet is not a fault.
set -euo pipefail
NAME="$(basename "$0")"; DIR="$(cd "$(dirname "$0")" && pwd)"
usage() { { echo "$NAME: $1"; echo "usage: $NAME <ssh_host> <targets_file> <local_git_dir> <notify_cmd>"; echo "example: $NAME vault ~/bin/backup/_vault_targets.tsv ~/.local/share/vault/private.git ~/bin/ntfy/ntfy_notification_send.sh"; awk 'NR==1{next} /^#/{sub(/^# ?/, ""); print; next} {exit}' "$0"; } >&2; exit 1; }
[ "$#" -eq 4 ] || usage "Wrong number of arguments"
[ -x "$4" ] || usage "Not executable: $4"
wrong=""
"$DIR/vault_send.sh" "$1" "$2" "$3" || wrong="控えの一部か全部を、さくらのサーバーへ送れませんでした。"
if s="$(timeout 30 ssh -o BatchMode=yes -o ConnectTimeout=15 "$1" status)"; then
  echo "$NAME: $s" >&2; first="${s%%$'\n'*}"
  if [[ "$first" == *STOPPED* || "$first" == *FAILED* ]]; then wrong+="サーバーの毎日の写しが止まっています。"
  elif at="$(date -d "${first:0:19}" +%s 2>/dev/null)" && [ $(($(date +%s) - at)) -gt 176400 ]; then wrong+="サーバーの毎日の写しが 2 日以上できていません。"; fi
elif [ -z "$wrong" ]; then wrong="さくらのサーバーの状態を見られませんでした。"; fi
[ -z "$wrong" ] || { printf '%s次にすること: Claude に「控えを見て」と言ってください。\n' "$wrong" | "$4"; exit 1; }
