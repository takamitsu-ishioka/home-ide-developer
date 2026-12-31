#!/usr/bin/env bash
# Put the keys back: open the newest bin/backup/_keys/keys_*.tar.gpg in the home of <user>. Run as root, in a terminal.
# A person types the passphrase of the sealed key file (the paper note). A key that is already there is replaced.
set -euo pipefail
NAME="$(basename "$0")"
usage() { { echo "$NAME: $1"; echo "usage: $NAME <user>"; echo "example: $NAME developer"; awk 'NR==1{next} /^#/{sub(/^# ?/, ""); print; next} {exit}' "$0"; } >&2; exit 1; }
[ "$#" -eq 1 ] || usage "Wrong number of arguments"
home="$(getent passwd "$1" | cut -d: -f6)"; [ -d "$home" ] || usage "No home: $1"
f="$(find "$home/bin/backup/_keys" -name 'keys_*.tar.gpg' 2>/dev/null | sort | tail -1)"; [ -n "$f" ] || usage "No sealed key file; run restore_fetch.sh first"
W="$(mktemp -d)"; trap 'rm -rf "$W"' EXIT; export GNUPGHOME="$W"
echo "Input:  $f" >&2; echo "Output: the keys, in $home" >&2
for try in 1 2 3; do
  read -r -s -p "Passphrase of the sealed key file, from your paper note: " p </dev/tty; echo >&2
  if gpg --batch --quiet --no-symkey-cache --pinentry-mode loopback --passphrase-fd 3 --decrypt "$f" 3< <(printf '%s' "$p") 2>/dev/null | gzip -c >"$W/t.gz"; then
    unset p; zcat "$W/t.gz" | runuser -u "$1" -- tar -xpf - -C "$home"
    chmod 700 "$home/.ssh"; echo "$NAME: ok, $(zcat "$W/t.gz" | tar -tf - | wc -l) files" >&2; exit 0
  fi
  echo "$NAME: it does not open with that ($try of 3)" >&2
done
echo "$NAME: not opened. Next: make keys, when you have the note at hand." >&2; exit 1
