#!/usr/bin/env bash
# The door of the backup server: the only program the key of the PC can start (forced command in authorized_keys).
# It lets that key add, never read, delete, or rewrite: git push without force, rsync without reading or deleting, and "status".
# Runs on the server. <vault_dir> holds files/ (rsync) and git/<name>.git. What was asked comes in SSH_ORIGINAL_COMMAND.
# rsync can still write over a file in files/. The daily copies made by vault_snapshot.sh, out of reach of this key, are for that.
set -euo pipefail
NAME="$(basename "$0")"
usage() { { echo "$NAME: $1"; echo "usage: $NAME <vault_dir>"; echo "example: SSH_ORIGINAL_COMMAND=status $NAME /home/vault"; awk 'NR==1{next} /^#/{sub(/^# ?/, ""); print; next} {exit}' "$0"; } >&2; exit 1; }
[ "$#" -eq 1 ] && [ -d "$1/files" ] && [ -d "$1/git" ] || usage "Not a vault"
V="$1"; asked="${SSH_ORIGINAL_COMMAND:-}"
if [ "$asked" = status ]; then
  cat "$V/status.txt" 2>/dev/null || echo "no daily copy yet"
  df -h --output=avail,pcent "$V" | tail -1 | awk '{print "free " $1 ", used " $2}'
elif [[ "$asked" =~ ^git-receive-pack\ \'/?([a-z0-9_-]+\.git)\'$ ]] && [ -d "$V/git/${BASH_REMATCH[1]}" ]; then
  exec git -c core.hooksPath=/dev/null -c receive.denyDeletes=true -c receive.denyNonFastForwards=true -c receive.fsckObjects=true receive-pack "$V/git/${BASH_REMATCH[1]}"
elif [[ "$asked" == "rsync --server "* ]]; then
  exec rrsync -wo -munge -no-del "$V/files" # munge: a link sent here cannot lead a later write out of files/
else
  echo "$NAME: refused" >&2; exit 1
fi
