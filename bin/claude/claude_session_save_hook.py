"""Implementation for claude_session_save_hook.sh; do not run directly.

Reads the hook input (JSON on stdin) and prints its session_id when the session
is a conversation with a human; prints nothing for sessions that a script
started with claude -p (entrypoint sdk-*) or when the input has no session.
"""
import json
import sys

from claude_session_list import find_session_by_id
from claude_session_save_inspect import inspect

try:
    data = json.load(sys.stdin)
except json.JSONDecodeError:
    sys.exit("claude_session_save_hook: the hook input is not JSON")
session_id = data.get("session_id") or ""
session = find_session_by_id(session_id) if session_id else None
if session:
    started, interactive = inspect(session["path"])
    if started and interactive:
        print(session_id)
