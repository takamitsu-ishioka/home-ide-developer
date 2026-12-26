#!/usr/bin/env bash
# List the repositories that have something not yet on their remote: commits, changed files, new files.
# stdin: tsv of git_local_repos_list.sh. stdout: path, visibility (public|private), branch, ahead, behind, changed, new, note.
# Repositories with nothing left are not shown. Fetches from the remotes; changes no file and no branch.
set -euo pipefail
NAME="$(basename "$0")"; HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
usage() {
  { echo "$NAME: $1"; echo "usage: $NAME (tsv|json)"; echo "example: git_local_repos_list.sh ~ tsv | $NAME tsv"
    awk 'NR>1 && /^#/{sub(/^# ?/,""); print; next} NR>1{exit}' "$0"; } >&2
  exit 1
}
[ "$#" -eq 1 ] || usage "Wrong number of arguments"
case "$1" in tsv|json) ;; *) usage "Not tsv or json: $1" ;; esac
[ ! -t 0 ] || usage "Give the list of repositories on stdin"
python3 "$HERE/git_repos_pending_list.py" "$1"
echo "Next: read what is new, commit what may be shown, then git_push_safe.sh <repo_dir>" >&2
