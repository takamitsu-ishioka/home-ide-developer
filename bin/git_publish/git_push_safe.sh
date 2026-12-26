#!/usr/bin/env bash
# Push the commits of <repo_dir> to the branch they follow, after looking at the remote and at what would be shown.
# Fetches first and stops when the remote has commits that are not here. Never forces, never merges, never commits.
# Then every line added by every commit, and the commit messages, go through text_secret_check.sh with
# _secret_words.tsv next to this script. If anything is found, nothing is pushed.
# Pictures and other binary files cannot be checked; their names are shown.
# --dry-run: do all of that but do not push. --confirm: ask before pushing.
# Exit code: 0 pushed or nothing to push, 2 something found, 1 error or the remote is ahead.
set -euo pipefail
NAME="$(basename "$0")"; HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; WORDS="$HERE/_secret_words.tsv"
usage() {
  { echo "$NAME: $1"; echo "usage: $NAME <repo_dir> [--dry-run] [--confirm]"; echo "example: $NAME ~/imc --dry-run"
    awk 'NR>1 && /^#/{sub(/^# ?/,""); print; next} NR>1{exit}' "$0"; } >&2
  exit 1
}
dry_run=false; confirm=false; args=()
for a in "$@"; do case "$a" in --dry-run) dry_run=true ;; --confirm) confirm=true ;; --*) usage "Unknown option: $a" ;; *) args+=("$a") ;; esac; done
[ "${#args[@]}" -eq 1 ] || usage "Wrong number of arguments"
[ -e "${args[0]}/.git" ] || usage "Not the top folder of a repository: ${args[0]}"
[ -f "$WORDS" ] || usage "$WORDS not found (copy secret_words.tsv.template)"
cd "${args[0]}"
say() { echo "$NAME: $*" >&2; }

git fetch -q || { say "could not fetch. Next: check the network and try again"; exit 1; }
upstream="$(git rev-parse --abbrev-ref '@{u}' 2>/dev/null)" || { say "this branch follows no remote branch. Next: decide where it goes, then git push -u"; exit 1; }
branch="$(git config "branch.$(git branch --show-current).merge")"; remote="${upstream%%/*}"
head="$(git rev-parse HEAD)"
if [ "$(git rev-list --count "HEAD..@{u}")" -gt 0 ]; then
  git log --oneline "HEAD..@{u}" >&2; say "the remote has the commits above, which are not here. Next: read them, take them in, and try again"; exit 1
fi
[ "$(git rev-list --count "@{u}..HEAD")" -gt 0 ] || { say "nothing to push"; exit 0; }
{ echo "Repository: $PWD"; echo "To:         $(git remote get-url "$remote") ($upstream)"; echo "Commits:"; git log --oneline "@{u}..HEAD"; } >&2
binary="$(git log --numstat --format= "@{u}..HEAD" | awk -F'\t' '$1=="-"{print "  " $3}' | sort -u)"
[ -z "$binary" ] || printf 'Not checked (binary):\n%s\n' "$binary" >&2

work="$(mktemp -d)"; trap 'rm -rf "$work"' EXIT
# Each added line as "file:line<TAB>text"; a message line as "message of <commit><TAB>text".
git -c core.quotePath=false log -m -p -U0 --no-color --no-ext-diff --src-prefix=a/ --dst-prefix=b/ --format='%x01%h%n%B%x02' "@{u}..HEAD" | awk '
  /^\001/ {commit = substr($0, 2); message = 1; next}
  message { end = sub(/\002$/, ""); print "message of " commit "\t" $0; if (end) message = 0; next}
  /^diff --git / {header = 1; next}
  header && /^\+\+\+ / {file = substr($0, 7); sub(/\t$/, "", file); print "file name\t" file; next}
  /^@@ / {header = 0; split($3, at, ","); line = substr(at[1], 2) + 0; next}
  !header && /^\+/ {print file ":" line++ "\t" substr($0, 2)}' > "$work/lines"
code=0; cut -f2- "$work/lines" | "$HERE/text_secret_check.sh" "$WORDS" tsv > "$work/found" || code=$?
if [ "$code" -eq 2 ]; then
  awk -F'\t' 'NR==FNR{at[FNR]=$1; next} {print at[$1] "\t" $2 "\t" $3}' "$work/lines" "$work/found" | sort -u
  say "found the above; nothing was pushed. Next: fix the commits, or if it may be shown, add an ok line to $WORDS"; exit 2
fi
[ "$code" -eq 0 ] || { say "the check itself failed; nothing was pushed"; exit 1; }
say "checked $(wc -l < "$work/lines") lines: nothing found"
if $dry_run; then say "dry run; nothing was pushed. Next: run it without --dry-run"; exit 0; fi
if $confirm; then read -r -p "Push? [y/N] " yes < /dev/tty; [[ "$yes" = [yY] ]] || { say "not pushed"; exit 1; }; fi
git push -q "$remote" "$head:$branch"
say "pushed. Next: nothing to do"
