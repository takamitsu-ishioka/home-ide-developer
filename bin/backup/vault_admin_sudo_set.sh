#!/usr/bin/env bash
# Let the administrator of the backup server use sudo without a password. Do it only after vault_admin_key_move.sh: from then on the key guards it all.
# Uses the connection opened by vault_admin_open.sh. A person runs it in a terminal and types the password of the server, for the last time.
set -euo pipefail
NAME="$(basename "$0")"
usage() { { echo "$NAME: $1"; echo "usage: $NAME <ssh_admin_host> <key_that_must_be_gone> <socket>"; echo "example: $NAME vault-admin ~/.ssh/id_ed25519_sakura_admin ~/.ssh/vault-admin.sock"; awk 'NR==1{next} /^#/{sub(/^# ?/, ""); print; next} {exit}' "$0"; } >&2; exit 1; }
[ "$#" -eq 3 ] || usage "Wrong number of arguments"
[ ! -e "$2" ] || usage "The key is still on this PC; run vault_admin_key_move.sh first: $2"
ssh -S "$3" -O check "$1" 2>/dev/null || usage "Not open; run vault_admin_open.sh first"
echo "Output: $1:/etc/sudoers.d/90-vault-admin" >&2
ssh -S "$3" -t "$1" 'f=/etc/sudoers.d/90-vault-admin; t=$(mktemp); echo "ubuntu ALL=(ALL:ALL) NOPASSWD: ALL" >$t; sudo sh -c "visudo -cf $t >/dev/null && install -o root -g root -m 440 $t $f"; r=$?; rm -f $t; exit $r'
ssh -S "$3" "$1" 'sudo -k; sudo -n true' && echo "$NAME: Done. No password is asked from now on. Next: tell Claude that it is done." >&2
