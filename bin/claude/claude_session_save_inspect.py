"""inspect(): shared by claude_session_save.py and claude_session_save_hook.py; not run directly."""
import json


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
