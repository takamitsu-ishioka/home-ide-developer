#!/bin/bash
# Claude Code のセッションを、PLATON の AS IS 版(要約・編集・解説なし)の入力(input.json と media/)にする。
# 取り出すのは <from> 以上 <until> 未満の発言。時刻はローカルタイムの 'yyyy-mm-dd HH:MM:SS'。
# 実行したコマンドとその出力は含まない。Markdown の記号は外し、表とコードブロックは SVG の画像にする。
# <spec_json> に書くもの: 題・出どころ・話者名・待ち時間、補う場面(inserts)、差し替える図(code_figures)。
#   ひな形は claude_session_to_platon_spec.template.json。画像のパスは <spec_json> のある場所から見た相対パス。
# <out_dir> は新しく作る。既にあれば止まる(上書きしない)。
# --dry-run: 何も作らず、範囲に入る発言の時刻・話者・書き出しを TSV で stdout に出す。範囲を決めるときに使う。
# 記録には認証情報や私的な話が混ざりうる。公開する前に必ず中身を検査する。
set -euo pipefail

BASENAME="$(basename "$0")"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

usage() {
  {
    echo "$BASENAME: $1"
    echo "usage: $BASENAME <session_id>|<title_regex> <from> <until> <spec_json> <out_dir> [--dry-run]"
    echo "example: $BASENAME 501c69e7-ffc3-497d-87f2-1ccd397242ab '2026-12-17 05:00:00' '2026-12-17 10:19:00' spec.json platon_asis --dry-run"
    echo
    awk 'NR>1 && /^#/{sub(/^# ?/,""); print; next} NR>1{exit}' "$0"
  } >&2
}

if [ "$#" -lt 5 ] || [ "$#" -gt 6 ]; then usage "Wrong number of arguments"; exit 1; fi
if [ "$#" -eq 6 ] && [ "$6" != "--dry-run" ]; then usage "Invalid option: $6"; exit 1; fi
if [ ! -f "$4" ]; then usage "Spec not found: $4"; exit 1; fi
if [ -e "$5" ]; then usage "Output already exists: $5"; exit 1; fi

{
  echo "$BASENAME: reads:   session $1 ($2 <= t < $3), $4"
  echo "$BASENAME: creates: $5/input.json, $5/media/"
} >&2
exec python3 "$SCRIPT_DIR/claude_session_to_platon.py" "$1" "$2" "$3" "$4" "$5" "${6:-}"
