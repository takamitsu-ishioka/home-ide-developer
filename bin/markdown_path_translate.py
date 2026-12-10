import datetime
import json
import re
import subprocess
import sys

LANG = {"ja": "Japanese", "en": "English", "zh": "Chinese", "ko": "Korean",
        "fr": "French", "de": "German", "es": "Spanish"}
SRC, DST, MODE, FILE_PATH = sys.argv[1:5]
SRC_NAME, DST_NAME = LANG.get(SRC, SRC), LANG.get(DST, DST)
CJK = re.compile(r"[぀-ヿ㐀-鿿！-｠]")
WORDS = re.compile(r"[\u3040-\u30ff\u3400-\u9fff]")

SYSTEM = f"""You are a translator from {SRC_NAME} to {DST_NAME}. You translate small pieces of one Markdown document.
Each request gives where the piece sits (the file path, then the already-translated headings above it), sometimes the translation of the previous block, and then the {SRC_NAME} text to translate.
Use the location and the previous block only as context, to keep words, person and tone consistent. Never output them.
Translate the text into {DST_NAME}. Proper names may stay as they are.
Keep every token like ⟦T1⟧, ⟦U2⟧, ⟦L3⟧, ⟦/L3⟧ or ⟦S4⟧ exactly as it is. Text between ⟦L3⟧ and ⟦/L3⟧ is link text: translate it. ⟦S4⟧ separates the cells of a table row: translate each cell on its own and keep every separator, even when the cells look like one phrase. Keep Markdown emphasis such as **bold**.
Write the translation between a line "<out>" and a line "</out>". Nothing else."""


def log(msg):
    ts = datetime.datetime.now().strftime("%Y-%m-%d %H:%M:%S")
    print(f"{ts}(JST) {msg}", file=sys.stderr)


def protect(text):
    saved = []

    def keep(kind):
        def f(m):
            saved.append(m.group(0))
            return f"⟦{kind}{len(saved)}⟧"
        return f

    def link(m):
        saved.append(m.group(2))
        n = len(saved)
        return f"⟦L{n}⟧{m.group(1)}⟦/L{n}⟧"
    text = re.sub(r"`[^`]*`", keep("C"), text)
    text = re.sub(r"\[([^\]]*)\]\(([^)\s]*)\)", link, text)
    def alt(m):
        saved.append(m.group(1)); a = len(saved)
        saved.append(m.group(3)); b = len(saved)
        return f"⟦T{a}⟧{m.group(2)}⟦T{b}⟧"
    text = re.sub(r'(<[^>]*?\balt=")([^"]*)("[^>]*>)', alt, text)
    text = re.sub(r"<[^>]+>", keep("T"), text)
    text = re.sub(r"https?://[^\s)⟦⟧]+", keep("U"), text)
    return text, saved


def restore(text, saved):
    for i, s in enumerate(saved, 1):
        text = text.replace(f"⟦L{i}⟧", "[").replace(f"⟦/L{i}⟧", f"]({s})")
        for kind in "CUT":
            text = text.replace(f"⟦{kind}{i}⟧", s)
    return text


def peel(text):
    """前後の空白と、文全体を囲む印を外す。リンクの開き ⟦Ln⟧ と閉じ ⟦/Ln⟧ が両方外れるときだけ外す"""
    pre, mid, suf = re.fullmatch(r"((?:\s|⟦/?[A-Z]\d+⟧)*)(.*?)((?:\s|⟦/?[A-Z]\d+⟧)*)", text, re.S).groups()
    for n in re.findall(r"⟦L(\d+)⟧", pre):
        if f"⟦/L{n}⟧" not in suf:
            p2, m2, s2 = re.fullmatch(r"(\s*)(.*?)(\s*)", text, re.S).groups()
            return p2, m2, s2
    return pre, mid, suf


def copied(src, out):
    """訳に、原文の日本語が 3 文字以上続けて写されていれば True（固有名詞の取りこぼしもこれで見つかる）"""
    return any(run in src for run in re.findall(r"[\u3040-\u30ff\u3400-\u9fff]{3,}", out))


def tokens(text):
    return sorted(re.findall(r"⟦/?[A-Z]\d+⟧", text))


def ask(location, previous, source):
    """source は 1 つの文字列。訳を 1 つの文字列で返す。行数は問わない"""
    msg = "Location: " + " > ".join(location) + "\n"
    if previous is not None:
        msg += "Previous block (already translated, context only):\n" + previous + "\n"
    msg += "\nText to translate:\n" + source + "\n"
    fallback = None
    for attempt in (1, 2, 3):
        r = subprocess.run(
            ["claude", "-p", "--safe-mode", "--tools", "", "--strict-mcp-config", "--disable-slash-commands", "--model", "sonnet",
             "--system-prompt", SYSTEM, "--output-format", "text"],
            input=msg, capture_output=True, text=True)
        out = r.stdout.strip()
        if r.returncode != 0 and re.search(r"limit|resets", out + r.stderr, re.I):
            log("error: usage limit reached; stopping without retrying: " + (out or r.stderr)[:120])
            sys.exit(4)
        blocks = re.findall(r"<out>\s*\n(.*?)\n\s*</out>", out, re.S)
        res = "\n".join(x for x in blocks[-1].split("\n") if x.strip()) if blocks else ""
        shape = r.returncode == 0 and res.strip() != "" and tokens(source) == tokens(res)
        if shape:
            fallback = res
        if shape and not copied(source, res):
            return res
        log(f"warning: bad answer (attempt {attempt}) for {source[:40]!r}: rc={r.returncode} out={out[:120]!r}")
    if fallback is not None:
        log(f"warning: some {SRC_NAME} text was kept in the answer for {source[:40]!r}; using it")
        return fallback
    return None


def parse(lines):
    """Split into units: (kind, prefixes, texts, suffixes, level). kind 'raw' is copied as is."""
    units, i, fence = [], 0, False
    while i < len(lines):
        ln = lines[i]
        if ln.lstrip().startswith("```"):
            fence = not fence
            units.append(("raw", ln)); i += 1; continue
        if fence or not ln.strip() or re.fullmatch(r"\s*-{3,}\s*", ln) \
                or re.fullmatch(r"\s*\|?[\s:|-]*-[\s:|-]*\|?\s*", ln):
            units.append(("raw", ln)); i += 1; continue
        m = re.match(r"(#{1,6} )(.*)$", ln)
        if m:
            units.append(("heading", [m.group(1)], [m.group(2)], [""], len(m.group(1)) - 1)); i += 1; continue
        if ln.lstrip().startswith("|"):
            cells = ln.split("|")
            units.append(("table", cells)); i += 1; continue
        m = re.match(r"(\s*(?:[-*+]|\d+\.)\s+|>\s?)(.*?)( {2})?$", ln)
        if m:
            units.append(("item", [m.group(1)], [m.group(2)], [m.group(3) or ""], 0)); i += 1; continue
        pre, txt, suf = [], [], []
        while i < len(lines) and lines[i].strip() and not re.match(r"(#{1,6} |\s*(?:[-*+]|\d+\.)\s+|>|\s*\||\s*```|\s*-{3,}\s*$)", lines[i]):
            m = re.match(r"(.*?)( {2})?$", lines[i])
            pre.append(""); txt.append(m.group(1)); suf.append(m.group(2) or ""); i += 1
        units.append(("para", pre, txt, suf, 0))
    return units


def main():
    lines = sys.stdin.read().split("\n")
    units = parse(lines)
    todo = sum(1 for u in units if u[0] != "raw" and CJK.search("".join(u[1] if u[0] == "table" else u[2])))
    heads = {}   # level -> translated heading
    previous = None
    out, n, failed = [], 0, 0
    for u in units:
        if u[0] == "raw":
            out.append(u[1]); continue
        if u[0] == "table":
            cells = list(u[1])
            idx = [k for k, c in enumerate(cells) if CJK.search(c)]
            # セルの区切りを印 ⟦S n⟧ にして 1 行で渡す（セルの数は印の検査で守られる）
            src = "".join((f" ⟦S{j}⟧ " if j else "") + cells[k].strip() for j, k in enumerate(idx))
        else:
            src = "\n".join(u[2])
        level = u[4] if u[0] == "heading" else 99
        location = [FILE_PATH] + [heads[k] for k in sorted(heads) if k < level]
        if not CJK.search(src):
            out.extend(u[1][k] + t + u[3][k] for k, t in enumerate(u[2])) if u[0] != "table" else out.append("|".join(u[1]))
            continue
        n += 1
        log(f"{n}/{todo} {FILE_PATH} > {' > '.join(location[1:])[-60:]}")
        prot, saved = protect(src)
        pre, mid, suf = peel(prot)
        res = ask(location, previous if MODE == "path_prev" else None, mid)
        if res is None:
            failed += 1
            trans = src
        else:
            trans = restore(pre + res.strip() + suf, saved)
        if u[0] == "table":
            parts = re.split(r"\s*⟦S\d+⟧\s*", trans)
            if len(parts) != len(idx):
                failed += 1
                parts = [cells[k].strip() for k in idx]
            for k, t in zip(idx, parts):
                lead = re.match(r"\s*", cells[k]).group(0)
                tail = re.search(r"\s*$", cells[k]).group(0)
                cells[k] = lead + t.strip() + tail
            out.append("|".join(cells))
            previous = " | ".join(parts)
            continue
        if u[0] == "para":
            # 行数は AI に任せる。原文に強制改行（行末の空白 2 つ）があれば、訳の各行にも付ける
            tl = [x.strip() for x in trans.split("\n") if x.strip()]
            brk = "  " if any(u[3][:-1]) else ""
            for j, t in enumerate(tl):
                out.append(t + (u[3][-1] if j == len(tl) - 1 else brk))
            previous = "\n".join(tl)
            continue
        text = " ".join(x.strip() for x in trans.split("\n") if x.strip())
        out.append(u[1][0] + text + u[3][0])
        if u[0] == "heading":
            heads = {k: v for k, v in heads.items() if k < level}
            heads[level] = text
            previous = None
        else:
            previous = text
    sys.stdout.write("\n".join(out))
    if failed:
        log(f"warning: {failed} block(s) left untranslated")
        sys.exit(3)


main()
