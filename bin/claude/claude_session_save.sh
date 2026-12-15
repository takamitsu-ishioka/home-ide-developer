#!/bin/bash
# Claude Code のセッションを Markdown にして、決まった場所に <セッション開始の日時>.md で保存する。
# 保存先は claude_session_save_dir.txt に書く。日時はローカルタイムの yyyy-mm-dd_HH-MM-SS(Windows のファイル名に : は使えない)。
# latest は、最後に更新されたヒトとの対話。スクリプトが claude -p で作ったセッションは選ばない。
# 同じセッションを保存し直すと、同じファイルを新しい内容で置き換える。
# 保存したログには認証情報や私的な話が混ざりうる。公開する前に必ず検査する。
set -euo pipefail

BASENAME="$(basename "$0")"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

usage() {
  {
    echo "$BASENAME: $1"
    echo "usage: $BASENAME <latest|session_id> [--dry-run]"
    echo "example: $BASENAME latest"
    echo
    awk 'NR>1 && /^#/{sub(/^# ?/,""); print; next} NR>1{exit}' "$0"
  } >&2
}

dry_run=false
args=()
for arg in "$@"; do
  case "$arg" in
    --dry-run) dry_run=true ;;
    -*) usage "Unknown option: $arg"; exit 1 ;;
    *) args+=("$arg") ;;
  esac
done
if [ "${#args[@]}" -ne 1 ]; then
  usage "Expected exactly one session"
  exit 1
fi

out_dir="$(head -n 1 "$SCRIPT_DIR/claude_session_save_dir.txt")"
[ -n "$out_dir" ] || { echo "$BASENAME: empty claude_session_save_dir.txt. Next: write the output directory in it." >&2; exit 1; }
record="$(python3 "$SCRIPT_DIR/claude_session_save.py" "${args[0]}")"
IFS=$'\t' read -r session_id started path <<< "$record"
out="$out_dir/$started.md"

echo "Input:  $path" >&2
echo "Output: $out ($([ -e "$out" ] && echo replace || echo new))" >&2
if [ "$dry_run" = true ]; then
  echo "$BASENAME: dry run, nothing written. Next: run without --dry-run." >&2
  exit 0
fi
mkdir -p "$out_dir"
# 変換に失敗したとき、前に保存したログを壊さないように、書き終えてから置き換える
tmp="$out.tmp"
trap 'rm -f "$tmp"' EXIT
"$SCRIPT_DIR/claude_session_to_markdown.sh" "$session_id" > "$tmp"
[ -s "$tmp" ] || { echo "$BASENAME: empty result, nothing saved. Next: check claude_session_to_markdown.sh $session_id" >&2; exit 1; }
mv -f "$tmp" "$out"
echo "$out"
echo "$BASENAME: saved $(wc -c < "$out") bytes. Next: open the file; check for secrets before sharing it." >&2
