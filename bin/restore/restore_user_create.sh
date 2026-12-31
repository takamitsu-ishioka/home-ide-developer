#!/usr/bin/env bash
# Make the user everything belongs to. The scripts expect /home/<user>. Run as root. Safe to run again.
set -euo pipefail
NAME="$(basename "$0")"
usage() { { echo "$NAME: $1"; echo "usage: $NAME <user> <uid>"; echo "example: $NAME developer 1001"; awk 'NR==1{next} /^#/{sub(/^# ?/, ""); print; next} {exit}' "$0"; } >&2; exit 1; }
[ "$#" -eq 2 ] || usage "Wrong number of arguments"
[ "$(id -u)" = 0 ] || usage "Run it as root"
[[ "$1" =~ ^[a-z][a-z0-9_-]*$ && "$2" =~ ^[0-9]+$ ]] || usage "Bad user or uid"
if ! id "$1" >/dev/null 2>&1; then if getent passwd "$2" >/dev/null; then useradd -m -s /bin/bash "$1"; else useradd -m -u "$2" -s /bin/bash "$1"; fi; fi
usermod -aG sudo "$1"
echo "$1 ALL=(ALL) NOPASSWD: ALL" >"/etc/sudoers.d/$1"; chmod 440 "/etc/sudoers.d/$1"
echo "$NAME: ok, $(id "$1")" >&2
