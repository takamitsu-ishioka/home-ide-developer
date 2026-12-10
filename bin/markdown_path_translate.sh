#!/bin/bash
# Markdown の文書(stdin)を、書式の解析はスクリプト、翻訳は claude に分けて訳し、stdout へ出す。
# 書式（見出し・箇条・表・引用・コード・リンクの URL・HTML のタグ）はスクリプトが受け持ち、claude には文字列だけを渡す。
# 文字列ごとに、文脈として「ルートからの一本道のパス」（ファイルのパス＋上の見出しの翻訳済みの文字列）を付ける。
# mode が path_prev なら、同じ見出しの下の直前のまとまりの訳も付ける。
# 訳した結果は、数と印（⟦..⟧）が合うかをスクリプトで確かめる。合わなければ 1 回やり直し、だめなら原文のまま残して終了コード 3。
# 利用上限に達したら、やり直さずに終了コード 4 で止まる。
# 試作（2026-12-10）。今の translate.sh（丸ごと 1 回で渡す）と比べるためのもの。
set -euo pipefail

BASENAME="$(basename "$0")"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

usage() {
  {
    echo "$BASENAME: $1"
    echo "usage: $BASENAME <src_lang> <dst_lang> <path|path_prev> <file_path> < source.md > translated.md"
    echo "example: $BASENAME ja en path book/05_recursive.md < book/05_recursive.md > /tmp/05.en.md"
    echo
    awk 'NR>1 && /^#/{sub(/^# ?/,""); print; next} NR>1{exit}' "$0"
  } >&2
}

if [ "$#" -ne 4 ]; then
  usage "Wrong number of arguments"
  exit 1
fi
case "$3" in
  path|path_prev) ;;
  *) usage "Unknown mode: $3"; exit 1 ;;
esac
if [ -t 0 ]; then
  usage "No input on stdin"
  exit 1
fi

set +e
python3 -I "$SCRIPT_DIR/markdown_path_translate.py" "$1" "$2" "$3" "$4"
rc=$?
set -e
case "$rc" in
  0) echo "$BASENAME: done. Next: review the output, e.g. compare it with translate.sh's output" >&2 ;;
  4) echo "$BASENAME: stopped: usage limit reached. Next: wait until the limit resets, then rerun" >&2 ;;
  3) echo "$BASENAME: done, but some blocks were left untranslated (see warnings above). Next: rerun, or translate those blocks by hand" >&2 ;;
  *) echo "$BASENAME: failed (exit $rc). Next: check claude CLI auth/network and retry" >&2 ;;
esac
exit "$rc"
