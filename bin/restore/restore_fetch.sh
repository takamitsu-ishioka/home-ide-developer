#!/usr/bin/env bash
# Bring the files back from the newest daily copy on the backup server into the home of <user>. Run as root. Safe to run again: only what differs comes.
# A person types the passphrase of the key once. <vault_conf>: two lines, "host <user>@<address>" and "hostkey <type> <key>".
# Files of the home that the copy does not have are left alone.
set -euo pipefail
NAME="$(basename "$0")"
usage() { { echo "$NAME: $1"; echo "usage: $NAME <user> <vault_conf> <admin_key>"; echo "example: $NAME developer /root/vault.conf /root/id_admin"; awk 'NR==1{next} /^#/{sub(/^# ?/, ""); print; next} {exit}' "$0"; } >&2; exit 1; }
[ "$#" -eq 3 ] || usage "Wrong number of arguments"
[ -f "$2" ] || usage "No such file: $2"; [ -f "$3" ] || usage "No such file: $3"
home="$(getent passwd "$1" | cut -d: -f6)"; [ -d "$home" ] || usage "No home: $1"
to="$(awk '$1=="host"{print $2}' "$2")"; [[ "$to" =~ ^[a-z0-9_-]+@[A-Za-z0-9.-]+$ ]] || usage "Bad host in $2"
M="$(mktemp -d)"; trap 'ssh -F /dev/null -S "$M/s" -O exit "$to" 2>/dev/null || true; rm -rf "$M"' EXIT
install -m 600 "$3" "$M/k"; echo "${to#*@} $(awk '$1=="hostkey"{print $2, $3}' "$2")" >"$M/known"
ssh -F /dev/null -i "$M/k" -o IdentitiesOnly=yes -o IdentityAgent=none -o UserKnownHostsFile="$M/known" -o StrictHostKeyChecking=yes -M -S "$M/s" -o ControlPersist=yes -o ServerAliveInterval=30 "$to" true
R=(ssh -F /dev/null -S "$M/s" "$to"); copy="$("${R[@]}" 'sudo ls /var/vault' | grep '^20' | sort | tail -1)"
[ -n "$copy" ] || { echo "$NAME: no daily copy on the server" >&2; exit 1; }
{ echo "Input:  $to:/var/vault/$copy"; echo "Output: $home"; } >&2
get() { rsync -a --info=progress2 --no-inc-recursive -M--munge-links --rsync-path='sudo rsync' --chown="$1:$1" -e "ssh -F /dev/null -S $M/s" "$to:/var/vault/$copy/$2" "$3"; }
chown "$1:$1" "$home"; get "$1" files/ "$home/"
G="$home/.local/share/vault/private.git"; install -d -o "$1" -g "$1" "$home/.local" "$home/.local/share" "$home/.local/share/vault"; get "$1" git/private.git/ "$G/"
runuser -u "$1" -- git --git-dir="$G" config core.bare false
runuser -u "$1" -- sh -c "cd '$home' && git --git-dir='$G' --work-tree='$home' reset -q --hard main"
echo "$NAME: ok, $(find "$home" -xdev -type f | wc -l) files, from the copy $copy" >&2
