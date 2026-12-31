#!/usr/bin/env bash
# Move the administrator's key of the backup server from this PC to a USB memory, with a passphrase. What is already on the memory is not touched.
# Order: give a copy a passphrase, write it to <usb_dir>/vault_admin_key/, log in with the one on the memory, and only then, after asking, delete the one here.
# A person runs it in a terminal and types the new passphrase twice, then once more to log in. Stops before deleting when anything differs.
set -euo pipefail
NAME="$(basename "$0")"; DIR="$(cd "$(dirname "$0")" && pwd)"
usage() { { echo "$NAME: $1"; echo "usage: $NAME <ssh_admin_host> <key_here> <usb_dir> <socket>"; echo "example: $NAME vault-admin ~/.ssh/id_ed25519_sakura_admin /mnt/e ~/.ssh/vault-admin.sock"; awk 'NR==1{next} /^#/{sub(/^# ?/, ""); print; next} {exit}' "$0"; } >&2; exit 1; }
[ "$#" -eq 4 ] || usage "Wrong number of arguments"
[ -f "$2" ] && [ -f "$2.pub" ] || usage "No key here (moved already?): $2"
[ -t 0 ] || usage "Run it in a terminal"
if [[ "$3" =~ ^/mnt/([a-z])$ ]] && ! mountpoint -q "$3"; then sudo mkdir -p "$3"; sudo mount -t drvfs "${BASH_REMATCH[1]^^}:" "$3" -o "uid=$(id -u),gid=$(id -g)"; fi
[ -d "$3" ] && [ -w "$3" ] || usage "Cannot write there: $3"
U="$3/vault_admin_key"; [ ! -e "$U" ] || usage "Already there; look at it first: $U"
{ echo "Input:  $2"; echo "Output: $U/id_admin, id_admin.pub (new). Then $2 is deleted, after asking."; } >&2
M="$(mktemp -d -p /dev/shm)"; made=false; done_=false
trap 'rm -rf "$M"; if $made && ! $done_; then rm -rf "$U"; echo "$NAME: stopped. The key is still on this PC; what was written to the USB memory was taken back." >&2; fi' EXIT
install -m 600 "$2" "$M/k"
echo "1/3 A new passphrase for the key: 4 or 5 unrelated words are easy to type. Write it on the paper note first." >&2
ssh-keygen -q -p -P '' -f "$M/k"
if ssh-keygen -y -P '' -f "$M/k" >/dev/null 2>&1; then echo "$NAME: the passphrase was empty" >&2; exit 1; fi
made=true; mkdir "$U"; cp "$M/k" "$U/id_admin"; cp "$2.pub" "$U/id_admin.pub"; sync
cmp -s "$M/k" "$U/id_admin" || { echo "$NAME: what was written is not the same" >&2; exit 1; }
echo "2/3 Log in with the key on the USB memory: type the same passphrase." >&2
ssh -S "$4" -O exit "$1" 2>/dev/null || true
"$DIR/vault_admin_open.sh" "$1" "$3" "$4"
echo "3/3 The key on the USB memory works." >&2
read -r -p "Delete the key on this PC now? [y/N] " a
[ "$a" = y ] || { echo "$NAME: not deleted" >&2; exit 1; }
done_=true; rm -f "$2" "$2.pub"
echo "$NAME: Done. The key is only on the USB memory (and in the sealed key file). Next: tell Claude that it is done." >&2
