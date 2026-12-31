#!/usr/bin/env bash
# Make today's copy of the vault where the key of the PC cannot reach. Run daily by root on the backup server (systemd timer).
# Files that did not change are hard links to the copy before, so a copy costs only what changed. Nothing old is deleted.
# Stops, and says so in <vault_dir>/status.txt, when less than <min_free_gb> would be left: a person decides what to do then.
set -euo pipefail
NAME="$(basename "$0")"
usage() { { echo "$NAME: $1"; echo "usage: $NAME <vault_dir> <copies_dir> <min_free_gb>"; echo "example: $NAME /home/vault /var/vault 5"; awk 'NR==1{next} /^#/{sub(/^# ?/, ""); print; next} {exit}' "$0"; } >&2; exit 1; }
[ "$#" -eq 3 ] || usage "Wrong number of arguments"
[ -d "$1/files" ] && [ -d "$1/git" ] && [ -d "$2" ] || usage "No such directory"
[[ "$3" =~ ^[0-9]+$ ]] || usage "Not a number: $3"
tell() { printf '%s %s\n' "$(date '+%F %T')" "$1" >"$V/status.txt"; echo "$NAME: $1" >&2; }
V="$1"; C="$2"
trap 'tell "FAILED: the daily copy did not finish"' ERR
prev="$(find "$C" -mindepth 1 -maxdepth 1 -type d -name '20*' | sort | tail -1)"
free="$(df -BG --output=avail "$C" | tail -1 | tr -dc 0-9)"
[ "$free" -ge "$3" ] || { tell "STOPPED: only ${free}GB free, no copy was made"; exit 1; }
rm -rf "$C/.part"; mkdir "$C/.part"
rsync -a --no-devices --no-specials ${prev:+--link-dest="$prev/"} "$V/files" "$V/git" "$C/.part/"
new="$C/$(date +%Y-%m-%dT%H%M%S)"; mv -T "$C/.part" "$new"
n="$(find "$C" -mindepth 1 -maxdepth 1 -type d -name '20*' | wc -l)"
tell "ok: copy $(basename "$new"), $n copies kept, $(find "$new/files" -type f | wc -l) files"
