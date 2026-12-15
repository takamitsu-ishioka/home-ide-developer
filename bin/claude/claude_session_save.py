"""Implementation for claude_session_save.sh; do not run directly.

Picks one session and prints: session_id, start time (local, yyyy-mm-dd_HH-MM-SS), path.
"""
import json
import sys
from datetime import datetime

from claude_session_list import find_session_by_id, iter_sessions


def inspect(path):
    """Return (started, interactive) from the log itself, not from file times."""
    started, entrypoint = None, None
    with open(path, encoding="utf-8") as f:
        for line in f:
            try:
                obj = json.loads(line)
            except json.JSONDecodeError:
                continue
            started = started or obj.get("timestamp")
            entrypoint = entrypoint or obj.get("entrypoint")
            if started and entrypoint:
                break
    return started, not (entrypoint or "").startswith("sdk")


def main(arg):
    sessions = iter_sessions() if arg == "latest" else filter(None, [find_session_by_id(arg)])
    for s in sessions:
        started, interactive = inspect(s["path"])
        if started and (interactive or arg != "latest"):
            local = datetime.fromisoformat(started.replace("Z", "+00:00")).astimezone()
            print(s["session_id"], local.strftime("%Y-%m-%d_%H-%M-%S"), s["path"], sep="\t")
            return
    sys.exit(f"claude_session_save: no session found: {arg}. Next: see claude_session_list.sh tsv")


main(sys.argv[1])
