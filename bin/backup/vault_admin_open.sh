#!/usr/bin/env bash
# Open the administrator's connection to the backup server with the key on the USB memory. A person types the passphrase of the key once.
# While it is open, "ssh -S <socket> <ssh_admin_host> ..." needs neither the key nor the passphrase. It closes after 30 minutes without use, or with
#   ssh -S <socket> -O exit <ssh_admin_host>
# <usb_dir> is where the USB memory is seen, such as /mnt/e; a drive of Windows that is not mounted yet is mounted (sudo).
# The key is read from <usb_dir>/vault_admin_key/id_admin and is never left on the disk of this PC (only in memory, for a moment).
set -euo pipefail
NAME="$(basename "$0")"
usage() { { echo "$NAME: $1"; echo "usage: $NAME <ssh_admin_host> <usb_dir> <socket>"; echo "example: $NAME vault-admin /mnt/e ~/.ssh/vault-admin.sock"; awk 'NR==1{next} /^#/{sub(/^# ?/, ""); print; next} {exit}' "$0"; } >&2; exit 1; }
[ "$#" -eq 3 ] || usage "Wrong number of arguments"
[[ "$1" =~ ^[A-Za-z0-9][A-Za-z0-9._-]*$ ]] || usage "Bad host: $1"
if ssh -S "$3" -O check "$1" 2>/dev/null; then echo "$NAME: already open" >&2; exit 0; fi
if [[ "$2" =~ ^/mnt/([a-z])$ ]] && ! mountpoint -q "$2"; then sudo mkdir -p "$2"; sudo mount -t drvfs "${BASH_REMATCH[1]^^}:" "$2" -o "uid=$(id -u),gid=$(id -g)"; fi
[ -f "$2/vault_admin_key/id_admin" ] || usage "No key there. Is the USB memory in? $2/vault_admin_key/id_admin"
M="$(mktemp -d -p /dev/shm)"; trap 'rm -rf "$M"' EXIT
install -m 600 "$2/vault_admin_key/id_admin" "$M/k"
# -F /dev/null and no agent: only the key of the USB memory can open it, not another one lying around
c() { ssh -G "$1" | awk -v k="$2" '$1==k{print $2; exit}'; }
kh="$(ssh -G "$1" | awk '$1=="userknownhostsfile"{print $2; exit}')"
ssh -F /dev/null -i "$M/k" -o IdentitiesOnly=yes -o IdentityAgent=none -o PasswordAuthentication=no -o UserKnownHostsFile="${kh/#\~/$HOME}" -o StrictHostKeyChecking=yes \
  -p "$(c "$1" port)" -M -S "$3" -o ControlPersist=30m -o ServerAliveInterval=30 "$(c "$1" user)@$(c "$1" hostname)" true
ssh -S "$3" -O check "$1" 2>/dev/null || { echo "$NAME: it did not stay open" >&2; exit 1; }
echo "$NAME: open. It closes after 30 minutes without use." >&2
