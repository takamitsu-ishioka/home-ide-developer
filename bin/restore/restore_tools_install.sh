#!/usr/bin/env bash
# Install what does not come from Ubuntu: Claude Code, Codex, the AWS CLI, and the node_modules that are not in the backup. Run as root.
# One that fails is told and the others go on; none of them is needed by the watchers in cron.
set -euo pipefail
NAME="$(basename "$0")"
usage() { { echo "$NAME: $1"; echo "usage: $NAME <user>"; echo "example: $NAME developer"; awk 'NR==1{next} /^#/{sub(/^# ?/, ""); print; next} {exit}' "$0"; } >&2; exit 1; }
[ "$#" -eq 1 ] || usage "Wrong number of arguments"
home="$(getent passwd "$1" | cut -d: -f6)"; [ -d "$home" ] || usage "No home: $1"
as() { runuser -u "$1" -- env HOME="$home" PATH="$home/.local/bin:$PATH" bash -c "cd; $2"; }
bad=0; try() { local w="$1"; shift; if "$@" >&2; then echo "$NAME: ok $w" >&2; else echo "$NAME: FAILED $w" >&2; bad=1; fi; }
[ -x "$home/.local/bin/claude" ] || try "Claude Code" as "$1" 'set -o pipefail; curl -fsSL https://claude.ai/install.sh | bash'
command -v codex >/dev/null || try "Codex" npm install -g --silent @openai/codex
[ -x "$home/.local/bin/aws" ] || try "AWS CLI" as "$1" 'set -e; d=$(mktemp -d); curl -fsSL https://awscli.amazonaws.com/awscli-exe-linux-x86_64.zip -o $d/a.zip; unzip -q $d/a.zip -d $d; $d/aws/install -i ~/.local/aws-cli -b ~/.local/bin; rm -rf $d'
while IFS= read -r l; do d="$(dirname "$l")"; [ -d "$d/node_modules" ] || try "node_modules of ${d#"$home"/}" as "$1" "cd '$d' && npm ci --silent --no-audit --no-fund"; done \
  < <(find "$home/note-article-manager" "$home/projects" -maxdepth 4 -name package-lock.json -not -path '*/node_modules/*' 2>/dev/null)
[ "$bad" = 0 ] || echo "$NAME: some are missing. Next: make tools, to try those again." >&2
