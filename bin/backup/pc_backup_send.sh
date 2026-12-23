#!/usr/bin/env bash
# Back up files that exist only on this PC to a remote host, encrypted before they leave.
# Reads target paths relative to $HOME from stdin, one per line.
# Packs them with tar, encrypts with gpg (AES256, passphrase typed by a human on the
# terminal), decrypts once to prove the passphrase works, sends the file with rsync,
# and compares SHA-256 on both sides. Never deletes older backups.
# node_modules directories are left out, and targets inside .ssh are refused.
# Restore: gpg -d <file> | tar -xzf - -C <empty_dir>
set -euo pipefail
set +x
umask 077

SCRIPT_NAME="$(basename "${BASH_SOURCE[0]}")"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
OUT_DIR="$SCRIPT_DIR/_out"

usage() {
  echo "$SCRIPT_NAME: $1" >&2
  echo "usage: $SCRIPT_NAME <ssh_host> <remote_dir> [--dry-run] [--confirm] < targets.txt" >&2
  echo "example: $SCRIPT_NAME backup-host /path/to/backup --dry-run < $SCRIPT_DIR/backup_targets.txt" >&2
  awk 'NR==1{next} /^#/{sub(/^# ?/, ""); print; next} {exit}' "${BASH_SOURCE[0]}" >&2
}

dry_run=false
confirm=false
args=()
for arg in "$@"; do
  case "$arg" in
    --dry-run) dry_run=true ;;
    --confirm) confirm=true ;;
    --*) usage "Unknown option: $arg"; exit 1 ;;
    *) args+=("$arg") ;;
  esac
done
[ "${#args[@]}" -ge 2 ] || { usage "Too few arguments"; exit 1; }
[ "${#args[@]}" -le 2 ] || { usage "Too many arguments"; exit 1; }
[ ! -t 0 ] || { usage "No target list on stdin"; exit 1; }
host="${args[0]}"
remote_dir="${args[1]}"
[[ "$host" =~ ^[A-Za-z0-9][A-Za-z0-9._-]*$ ]] || { usage "Invalid ssh_host: $host"; exit 1; }
[[ "$remote_dir" =~ ^/[A-Za-z0-9._/-]+$ ]] || { usage "Invalid remote_dir: $remote_dir"; exit 1; }
[[ "$remote_dir" != /var/www* ]] || { usage "remote_dir must not be under /var/www"; exit 1; }

targets=()
while IFS= read -r t || [ -n "$t" ]; do
  [ -n "$t" ] || continue
  case "/$t/" in
    //*|*/../*|*/.ssh/*) echo "$SCRIPT_NAME: refused target: $t" >&2; exit 1 ;;
  esac
  [ -e "$HOME/$t" ] || { echo "$SCRIPT_NAME: target not found: $HOME/$t" >&2; exit 1; }
  targets+=("$t")
done
[ "${#targets[@]}" -gt 0 ] || { usage "Empty target list"; exit 1; }

name="pc_backup_$(date +%Y%m%dT%H%M%S).tar.gz.gpg"
echo "Input:  $HOME/ (before compression, without node_modules)" >&2
(cd "$HOME" && du -sch --exclude=node_modules -- "${targets[@]}") >&2
echo "Output: $OUT_DIR/$name (local), $host:$remote_dir/$name (remote)" >&2

if [ "$dry_run" = true ]; then
  echo "$SCRIPT_NAME: Dry run completed; nothing was written or sent." >&2
  echo "Next: rerun with --confirm instead of --dry-run." >&2
  exit 0
fi
[ -r /dev/tty ] && GPG_TTY="$(tty </dev/tty)" || { echo "$SCRIPT_NAME: A terminal is needed to type the passphrase." >&2; exit 1; }
export GPG_TTY
if [ "$confirm" = true ]; then
  read -r -p "Encrypt and send these? [y/N] " answer </dev/tty
  [ "$answer" = "y" ] || { echo "$SCRIPT_NAME: Aborted; nothing was sent." >&2; exit 1; }
fi

mkdir -p "$OUT_DIR"
file="$OUT_DIR/$name"
trap 'rm -f "$file.part"' EXIT

read -r -s -p "New passphrase (12 characters or more): " pass </dev/tty; echo >&2
[ "${#pass}" -ge 12 ] || { echo "$SCRIPT_NAME: Too short; nothing was sent." >&2; exit 1; }
read -r -s -p "The same passphrase again, read from your paper note: " pass2 </dev/tty; echo >&2
[ "$pass" = "$pass2" ] || { echo "$SCRIPT_NAME: The passphrases differ; nothing was sent." >&2; exit 1; }
unset pass2

# fd 3 carries the passphrase, so it appears neither in argv nor in the environment.
gpg_run() { gpg --batch --yes --quiet --no-symkey-cache --pinentry-mode loopback --passphrase-fd 3 "$@" 3< <(printf '%s' "$pass"); }

echo "$(date '+%F %T') 1/4 packing and encrypting" >&2
# tar exits 1 when a file changes while being read (Claude's log is always growing); 2 is an error.
{ rc=0; tar -C "$HOME" --exclude=node_modules --warning=no-file-changed -czf - -- "${targets[@]}" || rc=$?; [ "$rc" -le 1 ]; } \
  | gpg_run --symmetric --cipher-algo AES256 --compress-algo none --output "$file.part"
echo "$(date '+%F %T') 2/4 decrypting to check" >&2
count="$(gpg_run --decrypt "$file.part" | tar -tzf - | wc -l)"
unset pass
mv "$file.part" "$file"
echo "$(date '+%F %T') 3/4 sending $(du -h "$file" | cut -f1) ($count entries)" >&2
ssh -o BatchMode=yes "$host" "umask 077; mkdir -p '$remote_dir' && chmod 700 '$remote_dir'" </dev/null
rsync --partial --chmod=F600 --info=progress2 -e 'ssh -o BatchMode=yes' "$file" "$host:$remote_dir/" </dev/null >&2
echo "$(date '+%F %T') 4/4 comparing SHA-256" >&2
local_sum="$(sha256sum "$file" | cut -d' ' -f1)"
remote_sum="$(ssh -o BatchMode=yes "$host" "sha256sum '$remote_dir/$name'" </dev/null | cut -d' ' -f1)"
[ "$local_sum" = "$remote_sum" ] || { echo "$SCRIPT_NAME: SHA-256 differs. Next: send $file again." >&2; exit 1; }
printf '%s\t%s\t%s\n' "$name" "$count" "$local_sum"
echo "$SCRIPT_NAME: Done. Next: keep the passphrase on paper, away from this PC." >&2
