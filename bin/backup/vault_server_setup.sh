#!/usr/bin/env bash
# Prepare the backup server, once. A person runs it in a terminal and types the password of the server for sudo.
# After it, the key <pc_public_key> can only add to the server (vault_gate.sh), and root there keeps daily copies (vault_snapshot.sh).
# <ssh_admin_host> is the Host in ~/.ssh/config that uses the administrator's key. Safe to run again.
set -euo pipefail
NAME="$(basename "$0")"; DIR="$(cd "$(dirname "$0")" && pwd)"
usage() { { echo "$NAME: $1"; echo "usage: $NAME <ssh_admin_host> <pc_public_key>"; echo "example: $NAME vault-admin ~/.ssh/id_ed25519_vault_pc.pub"; awk 'NR==1{next} /^#/{sub(/^# ?/, ""); print; next} {exit}' "$0"; } >&2; exit 1; }
[ "$#" -eq 2 ] || usage "Wrong number of arguments"
[[ "$1" =~ ^[A-Za-z0-9][A-Za-z0-9._-]*$ ]] || usage "Bad host: $1"
[[ "$2" == *.pub ]] && ssh-keygen -lf "$2" >/dev/null 2>&1 || usage "Not a public key: $2"
[ -t 0 ] || usage "Run it in a terminal: sudo on the server asks for the password"
{ echo "Input:  $DIR/vault_*.sh, $2"; echo "Output: $1: user vault, /home/vault, /var/vault, /usr/local/lib/vault, a daily timer, sshd settings, 1GB swap"; } >&2
W="$(mktemp -d)"; trap 'rm -rf "$W"' EXIT
cp "$DIR/vault_gate.sh" "$DIR/vault_snapshot.sh" "$DIR/vault_server_setup_remote.sh" "$W/"; cp "$2" "$W/pc.pub"
rsync -a --delete -e 'ssh -o BatchMode=yes' "$W/" "$1:vault_setup_in/"
ssh -t "$1" 'sudo bash vault_setup_in/vault_server_setup_remote.sh; r=$?; rm -rf vault_setup_in; exit $r'
echo "$NAME: Done. Next: tell Claude that it is done." >&2
