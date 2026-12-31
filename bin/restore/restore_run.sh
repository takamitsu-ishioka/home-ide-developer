#!/usr/bin/env bash
# Start the watchers and the fetching of mail (cron) on this machine. Run as root, in a terminal.
# Two machines must not do it at the same time: every notice would come twice and the two would fight over the mail. So a person is asked first.
set -euo pipefail
NAME="$(basename "$0")"
usage() { { echo "$NAME: $1"; echo "usage: $NAME <user>"; echo "example: $NAME developer"; awk 'NR==1{next} /^#/{sub(/^# ?/, ""); print; next} {exit}' "$0"; } >&2; exit 1; }
[ "$#" -eq 1 ] || usage "Wrong number of arguments"
home="$(getent passwd "$1" | cut -d: -f6)"; [ -x "$home/bin/cron/cron_register.sh" ] || usage "Not built yet: make build"
read -r -p "Is the old PC off, or are its jobs stopped (crontab -r there)? [y/N] " a </dev/tty
[ "$a" = y ] || { echo "$NAME: not started. Next: stop the old one, then make run." >&2; exit 1; }
if [ -d /run/systemd/system ]; then systemctl enable --now cron; else service cron start; fi
runuser -u "$1" -- env HOME="$home" bash -c 'cd; bin/cron/cron_register.sh'
[ -d /mnt/c ] || echo "$NAME: this is not a Windows PC: the two jobs that copy PLATON files from /mnt/c find nothing here" >&2
echo "$NAME: running. Next: log in as $1 (su - $1) and start claude." >&2
