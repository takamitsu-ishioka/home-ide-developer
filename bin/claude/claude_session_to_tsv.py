"""Implementation for claude_session_to_tsv.sh; do not run directly.

Turns one Claude Code session (jsonl) into the dialogue log original: one
line per utterance, timestamp <TAB> session_id <TAB> User|AI <TAB> text.
Only what each side showed the other: the human's messages (also those typed
while Claude was working) and Claude's text blocks. Thinking, tool calls,
tool results, control tags inserted by Claude Code and background
notifications are left out. In the text, a backslash is doubled, a newline
becomes \\n and a tab \\t, so every utterance is one line. The argument is
resolved as an exact session_id first, then as a regex against session titles.
"""
import json
import os
import re
import sys
from datetime import datetime

import claude_session_list

# Claude Code が会話に差し込む制御用の文字列（人が書いたものではない）
SYSTEM_TAGS = (
    "ide_selection|ide_opened_file|system-reminder|command-name|command-message|command-args"
    "|local-command-caveat|local-command-stdout|local-command-stderr|previous-conversation"
)
SYSTEM_TAG_PATTERN = re.compile(rf"<({SYSTEM_TAGS})[^>]*>.*?</\1>", re.DOTALL)


def fail(message):
    print(f"claude_session_to_tsv.py: {message}", file=sys.stderr)
    raise SystemExit(1)


def extract_user_text(content):
    parts = []
    for block in content:
        if block.get("type") != "text":
            continue
        text = SYSTEM_TAG_PATTERN.sub("", block.get("text", ""))
        text = text.strip()
        if text:
            parts.append(text)
    return "\n\n".join(parts)


def extract_assistant_text(content):
    parts = []
    for block in content:
        if block.get("type") != "text":
            continue
        text = block.get("text", "").strip()
        if text:
            parts.append(text)
    return "\n\n".join(parts)


def queued_human_text(obj):
    """Return text typed while Claude was working (logged as an attachment, not a user message)."""
    attachment = obj.get("attachment") or {}
    if obj.get("type") != "attachment" or attachment.get("type") != "queued_command":
        return ""
    if (attachment.get("origin") or {}).get("kind") != "human":
        return ""
    prompt = attachment.get("prompt") or ""
    if isinstance(prompt, str):
        prompt = [{"type": "text", "text": prompt}]
    return extract_user_text(prompt)


def is_human(obj, content):
    """False for "user" entries that Claude Code itself wrote: background notifications,
    messages from other sessions, summaries after compaction, and inserted text such as
    skill manuals. The line naming a pasted image's file is kept: it shows what the human pasted."""
    if (obj.get("origin") or {}).get("kind", "human") != "human" or obj.get("isCompactSummary"):
        return False
    if not obj.get("isMeta"):
        return True
    texts = [b.get("text", "") for b in content if b.get("type") == "text"]
    return bool(texts) and all(x.lstrip().startswith("[Image: ") for x in texts)


def escape(text):
    return text.replace("\\", "\\\\").replace("\n", "\\n").replace("\t", "\\t")


def local_iso(iso_timestamp):
    if not iso_timestamp:
        return ""
    return datetime.fromisoformat(iso_timestamp).astimezone().isoformat(timespec="seconds")


def convert(jsonl_path, session_id):
    with open(jsonl_path, encoding="utf-8") as f:
        for number, line in enumerate(f, 1):
            try:
                obj = json.loads(line)
            except json.JSONDecodeError:
                # 壊れた行（例: クラッシュで NUL が書かれた行）は飛ばし、場所を知らせる
                print(f"claude_session_to_tsv.py: {jsonl_path}:{number}: unreadable line skipped", file=sys.stderr)
                continue
            if obj.get("isSidechain"):
                continue
            t = obj.get("type")
            queued = queued_human_text(obj)
            if queued:
                role, text = "User", queued
            else:
                if t not in ("user", "assistant"):
                    continue
                content = obj.get("message", {}).get("content", [])
                if isinstance(content, str):
                    content = [{"type": "text", "text": content}]
                if t == "user" and not is_human(obj, content):
                    continue
                text = extract_user_text(content) if t == "user" else extract_assistant_text(content)
                role = "User" if t == "user" else "AI"
            if text:
                print(f"{local_iso(obj.get('timestamp'))}\t{session_id}\t{role}\t{escape(text)}")


def main():
    if len(sys.argv) != 2:
        fail("expected exactly one argument: <session_id> or <title_regex>")
    try:
        session = claude_session_list.resolve_session(sys.argv[1])
    except claude_session_list.SessionResolutionError as e:
        fail(str(e))
    convert(session["path"], session["session_id"])


if __name__ == "__main__":
    try:
        main()
    except BrokenPipeError:
        # downstream (e.g. `| head`) stopped reading early; not an error
        os.dup2(os.open(os.devnull, os.O_WRONLY), sys.stdout.fileno())
        sys.exit(0)
    finally:
        try:
            sys.stdout.close()
        except BrokenPipeError:
            pass  # interpreter-shutdown flush of the (now devnull'd) stdout
