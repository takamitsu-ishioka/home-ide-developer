#!/usr/bin/env bash
# Check git_push_safe.sh and text_secret_check.sh with throw-away repositories and a made-up word list.
# Uses a copy of the scripts, so _secret_words.tsv is not read. Nothing leaves this PC.
set -euo pipefail
NAME="$(basename "$0")"; HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if [ "$#" -ne 1 ] || [ "$1" != run ]; then { echo "$NAME: Say run"; echo "usage: $NAME run"; echo "example: $NAME run"; sed -n '2,3s/^# //p' "$0"; } >&2; exit 1; fi
W="$(mktemp -d)"; trap 'rm -rf "$W"' EXIT; mkdir "$W/t"; cp "$HERE"/{git_push_safe.sh,text_secret_check.sh,text_secret_check.py} "$W/t/"
printf 'ok\t%s\nng\tFoobar\n' "me@shown"".jp" > "$W/t/_secret_words.tsv"
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.com GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.com
git init -q --bare -b main "$W/r.git"; git clone -q "$W/r.git" "$W/a" 2>/dev/null; cd "$W/a"; git checkout -q -b main 2>/dev/null || true
echo start > f; git add f; git commit -qm start; git push -q -u origin main
SHOWN="me@shown"".jp"; HIDDEN="you@secret"".jp"; ADDRESS="8.8"".8.8"
P="$W/t/git_push_safe.sh"; there() { git -C "$W/r.git" rev-parse main; }
expect() {  # <what> <exit code> <text in the output> <pushed: yes|no> <args...>
  local before out code=0; before="$(there)"; out="$("$P" "$W/a" "${@:5}" 2>&1)" || code=$?
  local pushed=no; [ "$(there)" = "$before" ] || pushed=yes
  if [ "$code" = "$2" ] && [ "$pushed" = "$4" ] && grep -qF -- "$3" <<<"$out"; then echo "ok   $1"; else echo "FAIL $1 (exit $code, pushed $pushed)"; echo "$out"; exit 1; fi
}
add() { mkdir -p "$(dirname "$1")"; printf '%s\n' "$2" >> "$1"; git add -A; git commit -qm "${3:-change}"; }
undo() { git reset -q --hard origin/main; }
expect "nothing to push" 0 "nothing to push" no
add f "write to $SHOWN, 192.168.0.1, a@example.com, version 1.2.3"; expect "dry run does not push" 0 "dry run" no --dry-run
expect "clean text is pushed" 0 "pushed" yes
add "日本 語.md" "$HIDDEN"; expect "mail address, with the file and line" 2 "日本 語.md:1	mail address	$HIDDEN" no; undo
add f "the FOOBAR job"; expect "listed word, not repeated in full" 2 "word	foo…" no; undo
add f ok "for Foobar"; expect "word in a commit message" 2 "message of" no; undo
add Foobar.txt x; expect "word in a file name" 2 "file name	word" no; undo
add f "k = AKIA$(printf 'A%.0s' {1..16})"; expect "key" 2 "aws key" no; git rm -q f; git commit -qm gone; expect "a key deleted by a later commit is still found" 2 "aws key" no; undo
add f "++ server $ADDRESS"; expect "line that starts with ++" 2 "ip address" no; undo
printf '\0\1' > p.bin; git add -A; git commit -qm pic; expect "binary file is named" 0 "p.bin" yes
git clone -q "$W/r.git" "$W/b"; (cd "$W/b"; echo other >> f; git commit -qam other; git push -q); add f mine; expect "stops when the remote is ahead" 1 "not here" no
echo "$NAME: all ok" >&2
