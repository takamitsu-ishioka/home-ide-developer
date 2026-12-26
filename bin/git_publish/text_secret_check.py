"""Find text that should not be published. Called only by text_secret_check.sh.

stdout: line number, kind, what was found (partly hidden). Exit code 2 when something was found.
"""
import ipaddress, json, re, sys

RULES = [
    ("private key", r"-----BEGIN [A-Z ]*PRIVATE KEY-----"),
    ("aws key", r"\b(?:AKIA|ASIA)[A-Z0-9]{16}\b"),
    ("github token", r"\b(?:gh[pousr]_[A-Za-z0-9]{30,}|github_pat_[A-Za-z0-9_]{30,})"),
    ("api key", r"\b(?:sk-[A-Za-z0-9_-]{20,}|AIza[A-Za-z0-9_-]{30,}|xox[abprs]-[A-Za-z0-9-]{10,})"),
    ("login token", r"\beyJ[A-Za-z0-9_-]{15,}\.[A-Za-z0-9_-]{10,}"),
    ("password in url", r"[a-z]+://[^\s/:@]+:[^\s/:@${}<>]{3,}@[^\s]+"),
    ("password", r"(?i)\b(?:password|passwd|secret|api_?key|access_?token)\b[\"']?\s*[=:]\s*[\"'][^\"'\s$<>{}]{8,}[\"']"),
    ("secret topic", r"\b[A-Za-z0-9_-]+-[0-9a-f]{32,}\b"),
    ("mail address", r"[A-Za-z0-9._%+-]+@[A-Za-z0-9-]+(?:\.[A-Za-z0-9-]+)*\.[A-Za-z]{2,}"),
    ("ip address", r"(?<![\w.])(?:\d{1,3}\.){3}\d{1,3}(?![\w.]*\d)"),
    ("phone", r"(?<![\w-])0[5789]0-?\d{4}-?\d{4}(?![\w-])"),
    ("postal code", r"〒\s*\d{3}-?\d{4}"),
    ("home folder", r"/home/[a-z_][a-z0-9_-]*|(?:/mnt/c|[A-Za-z]:)[/\\]+Users[/\\]+[A-Za-z0-9._-]+"),
]
RULES = [(k, re.compile(p)) for k, p in RULES]
EXAMPLE = re.compile(r"(?:[@.]example\.(?:com|org|net|jp|co\.jp)|\.(?:example|invalid|test))$", re.I)
ANYONE = re.compile(r"[/\\](?:me|you|user|username|name)$", re.I)      # stands for the reader's own folder


def harmless(kind, found):
    if kind == "mail address":
        return bool(EXAMPLE.search(found))
    if kind == "home folder":
        return bool(ANYONE.search(found))
    if kind == "ip address":
        try:
            return not ipaddress.ip_address(found).is_global       # home and example addresses say nothing
        except ValueError:
            return True
    return False


def hide(text):
    return text[:3] + "…" if len(text) > 3 else "…"


def main(words_file, form):
    words, fine = [], set()
    with open(words_file, encoding="utf-8") as f:
        for l in f:
            if l.strip() and not l.startswith("#"):
                kind, word = l.rstrip("\n").split("\t")
                if kind == "ok":
                    fine.add(word.lower())
                elif kind == "ng":
                    words.append(word.lower())
                else:
                    sys.exit("text_secret_check: the first column must be ok or ng: " + kind)
    found = []
    for number, line in enumerate(sys.stdin.buffer, 1):
        line = line.decode("utf-8", "replace")
        low = line.lower()
        found += [(number, "word", hide(w)) for w in words if w in low]
        for kind, rule in RULES:
            for m in rule.finditer(line):
                if m[0].lower() not in fine and not harmless(kind, m[0]):
                    found.append((number, kind, m[0] if kind in ("mail address", "ip address", "home folder") else hide(m[0])))
    if form == "json":
        print(json.dumps([dict(zip(("line", "kind", "found"), f)) for f in found], ensure_ascii=False, indent=2))
    else:
        for f in found:
            print("\t".join(map(str, f)))
    sys.exit(2 if found else 0)


main(*sys.argv[1:])
