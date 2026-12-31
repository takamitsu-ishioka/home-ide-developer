#!/usr/bin/env bash
# Send what is not public, and exists only on this PC, to the backup server. Only what changed goes. No passphrase, so cron can run it.
# <targets_file>: "git<TAB>path" for what is rewritten (history is kept), "files<TAB>path" for what is large or only grows. Paths are relative to $HOME.
# "files<TAB>." is the whole home: then nothing is forgotten, and only what is left out has to be written down.
# "skip<TAB>path" leaves out something inside a "files" path (what can be made again). Write the reason as a comment.
# "keys<TAB>list" leaves out every path of the list vault_keys_seal.sh reads: those go only in the sealed key file, never in plain.
# Never sent: .env (but .env*.template and .env*.example are), private keys, token.json, node_modules. A repository inside a "git" path stops it: git would keep only a mark of it.
# The key can only add: nothing on the server is read, deleted or rewritten. To restore, use the administrator's key.
# --dry-run: list what would go; write and send nothing.
set -euo pipefail
NAME="$(basename "$0")"
usage() { { echo "$NAME: $1"; echo "usage: $NAME <ssh_host> <targets_file> <local_git_dir> [--dry-run]"; echo "example: $NAME vault ~/bin/backup/_vault_targets.tsv ~/.local/share/vault/private.git --dry-run"; awk 'NR==1{next} /^#/{sub(/^# ?/, ""); print; next} {exit}' "$0"; } >&2; exit 1; }
[ "$#" -eq 3 ] || [ "$#" -eq 4 ] || usage "Wrong number of arguments"
[[ "$1" =~ ^[A-Za-z0-9][A-Za-z0-9._-]*$ ]] || usage "Bad host: $1"
[ -f "$2" ] || usage "No such file: $2"
dry=false; if [ "$#" -eq 4 ]; then [ "$4" = --dry-run ] || usage "Unknown option: $4"; dry=true; fi
host="$1"; targets="$(realpath "$2")"; G="$(realpath -m "$3")"
say() { echo "$(date '+%F %T') $NAME: $1" >&2; }
mkdir -p "$(dirname "$G")"; exec 9>"$G.lock"; flock -n 9 || { say "another run is still working; leaving it to that one"; exit 0; }
cd "$HOME"; in_git=(); in_files=(); skip=(); bad=0; keys=false
while IFS=$'\t' read -r kind path rest || [ -n "$kind" ]; do
  [ -n "$kind" ] && [[ "$kind" != \#* ]] || continue
  [ "$kind $path" = "files ." ] && { in_files+=(.); continue; }
  case "/$path/" in //*|*/../*|*/./*|*/.ssh/*) usage "Refused target: $path" ;; esac
  [ -z "$rest" ] || usage "Too many columns: $path"
  if [ "$kind" = skip ]; then skip+=(--exclude="/$path"); continue; fi
  if [ "$kind" = keys ]; then
    [ -f "$path" ] || usage "No list of keys, nothing is sent: $path"
    while IFS= read -r k || [ -n "$k" ]; do [[ -z "$k" || "$k" == [\#-]* ]] || skip+=(--exclude="/$k"); done <"$path"; keys=true; continue
  fi
  [ -e "$path" ] || { say "not found, the others go on: $path"; bad=1; continue; }
  case "$kind" in
    git) [ -z "$(find "$path" -name .git -print -quit)" ] || usage "A repository is inside; use files: $path"; in_git+=("$path") ;;
    files) in_files+=("$path") ;;
    *) usage "Not git, files, skip or keys: $kind" ;;
  esac
done <"$targets"
[[ " ${in_files[*]} " != *" . "* ]] || $keys || usage "The whole home needs a keys line, or keys would go in plain"
say "to $host: ${#in_git[@]} git targets, ${#in_files[@]} files targets"

g() { git --git-dir="$G" --work-tree="$HOME" -c core.hooksPath=/dev/null -c core.autocrlf=false -c commit.gpgsign=false "$@"; }
if [ "${#in_git[@]}" -gt 0 ]; then
  paths=("${in_git[@]}" ':(exclude,glob)**/.env' ':(exclude,glob)**/.env.[!t]*' ':(exclude,glob)**/*.pem' ':(exclude,glob)**/*.key' ':(exclude,glob)**/id_ed25519*' ':(exclude,glob)**/id_rsa*' ':(exclude,glob)**/token.json' ':(exclude,glob)**/node_modules/**' ':(exclude,glob)**/__pycache__/**')
  if $dry; then
    T="$(mktemp -d)"; git init -q --bare "$T/g"; (G="$T/g"; g add -f -A -n -- "${paths[@]}" | sed 's/^/git: /'); rm -rf "$T"
  else
    [ -d "$G" ] || { git init -q --bare -b main "$G"; git --git-dir="$G" config core.bare false; chmod 700 "$G"; }
    g add -f -A -- "${paths[@]}"
    if ! g diff --cached --quiet 2>/dev/null; then g commit -q -m "$(date '+%F %T')"; fi
    if g push -q "$host:private.git" HEAD:refs/heads/main; then say "git: $(g rev-parse --short HEAD), $(g ls-files | wc -l) files"; else say "git: could not send"; bad=1; fi
  fi
fi
if [ "${#in_files[@]}" -gt 0 ]; then
  opt=(-aR "${skip[@]}" --include='.env*.template' --include='.env*.example' --include=cacert.pem --exclude='.env*' --exclude='*.pem' --exclude='*.key' --exclude='id_ed25519*' --exclude='id_rsa*' --exclude=token.json --exclude=node_modules --exclude=__pycache__)
  if $dry; then
    T="$(mktemp -d)"; rsync "${opt[@]}" -n --out-format='files: %n' -- "${in_files[@]}" "$T/"; rm -rf "$T"
  else
    r=0; out="$(rsync "${opt[@]}" -z --timeout=120 --info=stats1 -e 'ssh -o BatchMode=yes -o ConnectTimeout=15' -- "${in_files[@]}" "$host:./")" || r=$?
    [ "$r" = 0 ] || [ "$r" = 24 ] || { say "files: rsync stopped with $r"; bad=1; } # 24: a file went away while being read
    say "files: $(echo "$out" | tr -s '\n' ' ')"
  fi
fi
[ "$bad" = 0 ] && say "ok" || say "NOT all was sent"
exit "$bad"
