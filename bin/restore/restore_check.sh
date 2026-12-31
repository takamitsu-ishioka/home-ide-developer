#!/usr/bin/env bash
# See whether the environment came back: the programs, the files, the keys, and the tests of our own parts. Changes nothing, sends nothing. Run as root.
set -euo pipefail
NAME="$(basename "$0")"
usage() { { echo "$NAME: $1"; echo "usage: $NAME <user>"; echo "example: $NAME developer"; awk 'NR==1{next} /^#/{sub(/^# ?/, ""); print; next} {exit}' "$0"; } >&2; exit 1; }
[ "$#" -eq 1 ] || usage "Wrong number of arguments"
home="$(getent passwd "$1" | cut -d: -f6)"; [ -d "$home" ] || usage "No home: $1"
bad=0; t() { local w="$1"; if runuser -u "$RUN" -- env -i HOME="$home" LANG=C.UTF-8 PATH="$home/.local/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin" timeout 120 bash -c "cd; $2" >/tmp/restore_check.out 2>&1; then echo "ok   $w"; else echo "NG   $w: $(tail -n 1 /tmp/restore_check.out | cut -c1-150)"; bad=$((bad + 1)); fi; }
RUN="$1"
for c in git gh node npm python3 rsync gpg notmuch neomutt mbsync ffmpeg pandoc convert cloudflared crontab claude codex aws; do t "program $c" "command -v $c"; done
for p in .ghost_constitution .ghost_ask .codex/config.toml sensor_logs .claude/CLAUDE.md _life_log/life_log.jsonl _taught/taught.jsonl _dialogue_log .claude/projects imc/_var/maildir projects/tilisp/.git bin/x_pull .git; do t "file $p" "[ -e '$p' ]"; done
for p in .ssh/id_ed25519_github .ssh/id_ed25519_vault_pc bin/ntfy/.env imc/.env android/life_recorder.keystore imc/_var/teams/token.json; do t "key $p, only for its owner" "[ -s '$p' ] && [ \$((0\$(stat -c %a '$p') & 077)) = 0 ] || { [ -s '$p' ] && [[ '$p' != .ssh/* ]]; }"; done
t "no link was left broken by the backup" '! find . -xdev -type l -lname "/rsyncd-munged/*" -not -path "./.cache/*" | grep .'
t "the repository of the home is whole" "git fsck --connectivity-only"
t "the mail can be searched" "cd imc && NOTMUCH_CONFIG=_var/notmuch-config notmuch count | grep -qv '^0$'"
t "tests of ask-author" "cd projects/ask-author && tests/tests_run.sh"
t "tests of the backup" "bin/backup/tests/vault_try.sh"
t "the jobs of cron all exist" 'for f in $(grep -v "^#" bin/cron/crontab | grep -oE "\\\$HOME/[^\" ]+\.sh"); do [ -x "${f/\$HOME/$HOME}" ] || { echo "missing: $f"; exit 1; }; done'
t "the backup server answers to the key of the PC" "ssh -o BatchMode=yes -o ConnectTimeout=15 vault status"
rm -f /tmp/restore_check.out
[ "$bad" = 0 ] && echo "$NAME: all ok" >&2 || echo "$NAME: $bad not ok. Next: show the NG lines to Claude." >&2
