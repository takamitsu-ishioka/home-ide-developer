#!/bin/bash
# Send one message (stdin) to ChatGPT's model through the Codex CLI and print its answer (stdout).
# "new" starts a conversation; its session_id appears on stderr. Pass that id to continue it.
# The message leaves this PC for OpenAI: do not put secrets in it. It uses the ChatGPT plan's quota.
# The other side only talks: it runs in an empty directory, read-only, without shell, browser or apps.
# It does read ~/.codex/AGENTS.md. The conversation stays in ~/.codex/sessions.
set -euo pipefail

BASENAME="$(basename "$0")"

usage() {
  {
    echo "$BASENAME: $1"
    echo "usage: $BASENAME new|<session_id> [--dry-run] < message.txt"
    echo "example: echo 'DJC の弱点を 3 つ挙げてください。' | $BASENAME new"
    echo "example: echo '2 つ目を詳しく。' | $BASENAME 01a01782-e9e4-7973-a588-b76662e8e961"
    echo
    awk 'NR>1 && /^#/{sub(/^# ?/,""); print; next} NR>1{exit}' "$0"
  } >&2
}

dry_run=false
args=()
for arg in "$@"; do
  case "$arg" in
    --dry-run) dry_run=true ;;
    -*) usage "Unknown option: $arg"; exit 1 ;;
    *) args+=("$arg") ;;
  esac
done
[ "${#args[@]}" -ge 1 ] || { usage "Too few arguments"; exit 1; }
[ "${#args[@]}" -le 1 ] || { usage "Too many arguments"; exit 1; }
session="${args[0]}"
[[ "$session" = new || "$session" =~ ^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$ ]] || { usage "Invalid session_id: $session"; exit 1; }
[ ! -t 0 ] || { usage "No message on stdin"; exit 1; }

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
mkdir "$work/empty"
cat > "$work/message"
grep -q '[^[:space:]]' "$work/message" || { usage "Empty message"; exit 1; }

echo "Input:  stdin ($(wc -m < "$work/message") characters)" >&2
echo "Output: OpenAI via codex (session: $session), answer to stdout" >&2
if [ "$dry_run" = true ]; then
  echo "$BASENAME: Dry run completed; nothing was sent. Next: rerun without --dry-run." >&2
  exit 0
fi

opts=(--json --skip-git-repo-check -o "$work/answer" -c 'sandbox_mode="read-only"')
for feature in shell_tool unified_exec apps plugins browser_use browser_use_external in_app_browser computer_use multi_agent image_generation view_image hooks; do
  opts+=(--disable "$feature")
done

cd "$work/empty"
echo "$(date '+%F %T') waiting for the answer" >&2
if [ "$session" = new ]; then
  cmd=(codex exec "${opts[@]}" -)
else
  cmd=(codex exec resume "${opts[@]}" "$session" -)
fi
if ! "${cmd[@]}" < "$work/message" > "$work/events" 2> "$work/errors" || [ ! -s "$work/answer" ]; then
  cat "$work/errors" >&2
  grep -E '"type":"(error|turn.failed)"' "$work/events" >&2 || true
  echo "$BASENAME: No answer. Next: check 'codex login status' and the plan's quota, then retry." >&2
  exit 1
fi
id="$(sed -n 's/.*"type":"thread.started","thread_id":"\([^"]*\)".*/\1/p' "$work/events" | head -1)"
cat "$work/answer"
[ -z "$(tail -c1 "$work/answer")" ] || echo
echo "$(date '+%F %T') done. Next: to continue, $BASENAME ${id:-$session} < message.txt" >&2
