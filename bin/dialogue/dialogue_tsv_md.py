"""Not run directly: called by dialogue_tsv_md.sh, and imported by
claude_session_to_markdown.py (render)."""
import re
import sys
from datetime import datetime

UNESCAPE = re.compile(r"\\(.)")


def unescape(text):
    return UNESCAPE.sub(lambda m: {"n": "\n", "t": "\t"}.get(m.group(1), m.group(1)), text)


def render(lines, ai_name):
    """TSV lines of the dialogue original -> Markdown (no trailing newline)."""
    out = []
    for n, line in enumerate(lines, 1):
        fields = line.rstrip("\n").split("\t", 3)
        if len(fields) != 4 or fields[2] not in ("User", "AI"):
            raise ValueError(f"line {n} is not timestamp<TAB>session<TAB>User|AI<TAB>text")
        ts, _, who, text = fields
        heading = "## 私：" if who == "User" else f"## {ai_name}:"
        if ts:
            heading += " " + datetime.fromisoformat(ts).strftime("%Y-%m-%d %H:%M:%S")
        out.append(f"{heading}\n{unescape(text)}")
    return "\n\n".join(out)


if __name__ == "__main__":
    try:
        print(render(sys.stdin, sys.argv[1]))
    except ValueError as e:
        print(f"dialogue_tsv_md.sh: {e}", file=sys.stderr)
        sys.exit(1)
    except BrokenPipeError:
        sys.exit(0)
