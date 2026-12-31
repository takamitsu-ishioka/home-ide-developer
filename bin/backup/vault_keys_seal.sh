#!/usr/bin/env bash
# Put every key of this PC (what vault_send.sh never sends) into one file encrypted with a passphrase, so that it can go to the backup server.
# A person runs it in a terminal, reads the list of names, and types the passphrase. Neither it nor a key is shown or logged.
# What goes in: the paths in <fixed_list> (one a line, relative to $HOME; one that does not exist is told and left out), and every .env, .env.*,
# *.pem, *.key, *.keystore, *.keystore.pass, id_*, token.json and _token found under $HOME, but templates and what is under a "-path" line of the list.
# The result is <out_dir>/keys_<time>.tar.gpg. Run it again after a key was added or changed. Older ones are kept.
# Open: gpg -d <file> | tar -xf - -C <empty_dir>
# --dry-run: only show the names.
set -euo pipefail
NAME="$(basename "$0")"
usage() { { echo "$NAME: $1"; echo "usage: $NAME <fixed_list> <out_dir> [--dry-run]"; echo "example: $NAME ~/bin/backup/_vault_keys.txt ~/bin/backup/_keys --dry-run"; awk 'NR==1{next} /^#/{sub(/^# ?/, ""); print; next} {exit}' "$0"; } >&2; exit 1; }
[ "$#" -eq 2 ] || [ "$#" -eq 3 ] || usage "Wrong number of arguments"
[ -f "$1" ] || usage "No such file: $1"
dry=false; if [ "$#" -eq 3 ]; then [ "$3" = --dry-run ] || usage "Unknown option: $3"; dry=true; fi
list="$(realpath "$1")"; out="$(realpath -m "$2")"; umask 077; cd "$HOME"
W="$(mktemp -d)"; trap 'rm -rf "$W"' EXIT; prune=()
trap 'echo "$NAME: failed at line $LINENO; no file was made" >&2; rm -f "${f:-$W/none}.part"' ERR
while IFS= read -r p || [ -n "$p" ]; do
  case "$p" in ''|\#*) ;; /*|*..*) usage "Refused path: $p" ;; -*) prune+=(-o -path "./${p#-}") ;;
    *) if [ -e "$p" ]; then echo "./$p"; else echo "$NAME: not there, left out: $p" >&2; fi ;; esac
done <"$list" >"$W/fixed"
# fixed: files under the listed folders; found: by name anywhere else
{ while IFS= read -r p; do find "$p" -type f; done <"$W/fixed"
  find . \( -name node_modules -o -name .git -o -name .cache -o -name .vscode-server -o -name snap -o -name site-packages "${prune[@]}" \) -prune -o -type f \
    \( -name .env -o -name '.env.*' -o -name '*.pem' -o -name '*.key' -o -name '*.keystore' -o -name '*.keystore.pass' -o -name 'id_rsa*' -o -name 'id_ed25519*' -o -name token.json -o -name _token \) \
    ! -name '*.template' ! -name '*.example' -print; } | { grep -vE '/(random_seed|[^/]*\.lock|S\.[^/]*)$' || true; } | sort -u >"$W/names"
n="$(wc -l <"$W/names")"; [ "$n" -gt 0 ] || usage "Nothing to put in"
{ echo "Input:  $n files:"; sed 's/^\.\//  /' "$W/names"; echo "Output: $out/keys_<time>.tar.gpg"; } >&2
if $dry; then echo "$NAME: dry run; nothing was written" >&2; exit 0; fi
{ : </dev/tty; } 2>/dev/null || usage "A terminal is needed to type the passphrase"
read -r -p "Put these in? [y/N] " a </dev/tty; [ "$a" = y ] || { echo "$NAME: stopped; nothing was written" >&2; exit 1; }
read -r -s -p "Passphrase, from your paper note (12 characters or more): " pass </dev/tty; echo >&2
[ "${#pass}" -ge 12 ] || { echo "$NAME: too short; nothing was written" >&2; exit 1; }
read -r -s -p "The same again: " pass2 </dev/tty; echo >&2
[ "$pass" = "$pass2" ] || { echo "$NAME: they differ; nothing was written" >&2; exit 1; }
# fd 3 carries the passphrase: not in argv, not in the environment
seal() { gpg --batch --yes --quiet --no-symkey-cache --pinentry-mode loopback --passphrase-fd 3 "$@" 3< <(printf '%s' "$pass"); }
mkdir -p "$out"; f="$out/keys_$(date +%Y%m%dT%H%M%S).tar.gpg"
# what is packed is summed on the way in; opened again, it has to give the same sum (a key that a program renews meanwhile does no harm)
tar -cf - --no-recursion -T "$W/names" | tee >(sha256sum >"$W/in") | seal --symmetric --cipher-algo AES256 --output "$f.part"
seal --decrypt "$f.part" | tee >(tar -tf - | wc -l >"$W/count") | sha256sum >"$W/back"; unset pass pass2
for _ in $(seq 50); do [ -s "$W/in" ] && [ -s "$W/count" ] && break; sleep 0.1; done
[ "$(cat "$W/count")" = "$n" ] && cmp -s "$W/in" "$W/back" || { rm -f "$f.part"; echo "$NAME: opened again, it is not the same; no file was made" >&2; exit 1; }
mv "$f.part" "$f"
echo "$NAME: Done. $n files, opened again and compared: $f" >&2
echo "Next: tell Claude that it is done." >&2
