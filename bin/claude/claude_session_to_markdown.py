"""Implementation for claude_session_to_markdown.sh; do not run directly.

Converts one Claude Code session to Markdown, by way of the dialogue log
original (claude_session_to_tsv.py). The argument is resolved as
an exact session_id first; if that doesn't match, it's tried as a regex
against session titles (see claude_session_list.py).
"""
import contextlib
import io
import os
import sys

import claude_session_list

# 発言の取り出し方は、対話ログの原本を作る claude_session_to_tsv.py だけが持つ。
# ここは、その原本を Markdown にするだけ（二次情報）。
from claude_session_to_tsv import SYSTEM_TAG_PATTERN, queued_human_text, fail  # noqa: F401
import claude_session_to_tsv

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "dialogue"))
from dialogue_tsv_md import render  # noqa: E402


def convert(jsonl_path, session_id=""):
    buf = io.StringIO()
    with contextlib.redirect_stdout(buf):
        claude_session_to_tsv.convert(jsonl_path, session_id)
    print(render(buf.getvalue().splitlines(), "Claude"))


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
