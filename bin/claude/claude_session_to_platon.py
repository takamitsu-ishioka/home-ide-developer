"""Implementation for claude_session_to_platon.sh; do not run directly.

Extracts the utterances of one Claude Code session in a time range and writes
the PLATON exchange format (input.json + media/). Nothing is summarized.
"""
import html
import json
import re
import shutil
import sys
import unicodedata
from datetime import datetime
from pathlib import Path

import claude_session_list
from claude_session_to_markdown import SYSTEM_TAG_PATTERN, queued_human_text

REQUIRED = {"title", "date_label", "summary", "provenance", "user_speaker", "assistant_speaker", "user_hold_ms", "inserts", "code_figures"}
COMMAND_TAG = re.compile(r"<(local-command-[a-z]+|command-message|command-args|task-notification)>.*?</\1>", re.DOTALL)
PASTED_TAG = re.compile(r"</?pasted_content[^>]*>")


def fail(message):
    print(f"claude_session_to_platon.py: {message}", file=sys.stderr)
    raise SystemExit(1)


def local_time(value, where):
    try:
        return datetime.strptime(value, "%Y-%m-%d %H:%M:%S").astimezone()
    except ValueError:
        fail(f"{where}: expected 'yyyy-mm-dd HH:MM:SS', got {value!r}")


def load_spec(path):
    spec = json.loads(path.read_text(encoding="utf-8"))
    if spec.keys() != REQUIRED:
        fail(f"{path}: expected exactly {sorted(REQUIRED)}. Next: start from claude_session_to_platon_spec.template.json")
    return spec


def utterances(path, start, end):
    """Yield (time, is_user, text) in log order."""
    with open(path, encoding="utf-8") as f:
        for line in f:
            obj = json.loads(line)
            if not obj.get("timestamp") or any(obj.get(k) for k in ("isSidechain", "isMeta", "isCompactSummary")):
                continue
            t = datetime.fromisoformat(obj["timestamp"].replace("Z", "+00:00")).astimezone()
            if not start <= t < end:
                continue
            queued = queued_human_text(obj)
            if queued:
                content, is_user = queued, True
            elif obj.get("type") in ("user", "assistant"):
                if (obj.get("origin") or {}).get("kind") == "task-notification":
                    continue
                content, is_user = (obj.get("message") or {}).get("content") or [], obj["type"] == "user"
            else:
                continue
            for block in [{"type": "text", "text": content}] if isinstance(content, str) else content:
                if block.get("type") != "text":
                    continue
                text = block["text"]
                if is_user:
                    for pattern in (SYSTEM_TAG_PATTERN, COMMAND_TAG, PASTED_TAG):
                        text = pattern.sub("", text)
                text = text.strip()
                if text and not (is_user and text.startswith("[Request interrupted")):
                    yield t, is_user, text


def width(s):
    return sum(1 if unicodedata.east_asian_width(c) in "WFA" else 0.56 for c in s)


def plain(s):
    """Drop Markdown marks, keep the words."""
    s = re.sub(r"\[([^\]]+)\]\((https?://[^)]+)\)", lambda m: m[1] if m[1].strip("/ ") in m[2] else f"{m[1]}（{m[2]}）", s)
    s = re.sub(r"\*\*(.+?)\*\*", r"\1", s, flags=re.S)
    return re.sub(r"`([^`\n]+)`", r"\1", s)


def wrap(s, limit):
    lines, cur = [], ""
    for c in s:
        if cur and width(cur + c) > limit:
            lines.append(cur)
            cur = ""
        cur += c
    return lines + [cur]


def svg(w, h, body):
    return (f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {w:.0f} {h:.0f}" width="{w:.0f}" height="{h:.0f}" '
            f'font-family="sans-serif" font-size="14"><rect width="{w:.0f}" height="{h:.0f}" fill="#ffffff"/>{body}</svg>\n')


def table_svg(lines):
    rows = [[c.strip() for c in re.split(r"(?<!\\)\|", s.strip()[1:].rstrip("|"))] for s in lines]
    del rows[1]
    k = len(rows[0])
    for r in rows:
        if len(r) > k:
            fail(f"table row has too many cells: {r}")
        r += [""] * (k - len(r))
    natural = [max(width(plain(r[j])) for r in rows) for j in range(k)]
    total, limit = sum(natural), 46
    caps = [max(n if total <= limit else limit * n / total, min(n, 5)) for n in natural]
    x = [0]
    for c in caps:
        x.append(x[-1] + c * 14 + 22)
    body, y = "", 0
    for ri, r in enumerate(rows):
        cells = [wrap(plain(r[j]), caps[j] + 0.6) for j in range(k)]
        h = max(map(len, cells)) * 20 + 12
        if ri == 0:
            body += f'<rect x="0" y="0" width="{x[-1]:.0f}" height="{h}" fill="#e8edf2"/>'
        for j in range(k):
            bold = ' font-weight="bold"' if ri == 0 or "**" in r[j] else ""
            for q, t in enumerate(cells[j]):
                body += f'<text x="{x[j] + 10:.0f}" y="{y + 21 + q * 20}" fill="#222222"{bold}>{html.escape(t)}</text>'
        y += h
        body += f'<path d="M0 {y}H{x[-1]:.0f}" stroke="#bbbbbb"/>'
    for v in x[1:-1]:
        body += f'<path d="M{v:.0f} 0V{y}" stroke="#dddddd"/>'
    return svg(x[-1], y, body), "表: " + " ／ ".join("｜".join(map(plain, r)) for r in rows)


def code_svg(lines):
    body = ""
    for i, s in enumerate(lines):
        x = 12
        for part in re.findall(r" +|[^ ]+(?: [^ ]+)*", s):  # keep runs of spaces as coordinates
            if part.strip():
                body += f'<text x="{x:.0f}" y="{i * 20 + 25}" fill="#222222">{html.escape(part)}</text>'
            x += width(part) * 14
    return (svg(max(map(width, lines)) * 14 + 28, len(lines) * 20 + 20, body),
            "図: " + " ／ ".join(s.strip() for s in lines if s.strip()))


class Writer:
    def __init__(self, spec, spec_dir, out_dir):
        self.spec, self.spec_dir, self.media = spec, spec_dir, out_dir / "media"
        self.events, self.count = [], 0
        self.media.mkdir(parents=True)

    def save(self, payload):
        self.count += 1
        name = f"v{self.count:02d}.svg"
        with open(self.media / name, "x", encoding="utf-8") as f:
            f.write(payload)
        return f"media/{name}"

    def code(self, lines):
        for figure in self.spec["code_figures"]:
            if lines[0].startswith(figure["starts_with"]):
                return self.save((self.spec_dir / figure["src"]).read_text(encoding="utf-8")), figure["alt"]
        payload, alt = code_svg(lines)
        return self.save(payload), alt

    def table(self, lines):
        payload, alt = table_svg(lines)
        return self.save(payload), alt

    def push(self, speaker, lines, image=None):
        text = "\n".join(re.sub(r"^#{1,4} ", "", s).rstrip() for s in plain("\n".join(lines)).split("\n")).strip()
        if image:
            self.events.append({"speaker": speaker, "text": text or "（図）", "images": [{"src": image[0], "alt": image[1]}]})
        elif text:
            self.events.append({"speaker": speaker, "text": text})

    def user(self, text):
        self.events.append({"speaker": self.spec["user_speaker"], "text": text, "hold_ms": self.spec["user_hold_ms"]})

    def markdown(self, speaker, text):
        lines, buf, i = text.split("\n"), [], 0
        while i < len(lines):
            head = lines[i].lstrip()
            if head.startswith("|") and i + 1 < len(lines) and re.match(r"^\s*\|[\s:|-]+\|\s*$", lines[i + 1]):
                j = i
                while j < len(lines) and lines[j].lstrip().startswith("|"):
                    j += 1
                self.push(speaker, buf, self.table(lines[i:j]))
                buf, i = [], j
            elif head.startswith("```"):
                j = i + 1
                while j < len(lines) and not lines[j].lstrip().startswith("```"):
                    j += 1
                if any(s.strip() for s in lines[i + 1:j]):
                    self.push(speaker, buf, self.code(lines[i + 1:j]))
                    buf = []
                i = j + 1
            else:
                buf.append(lines[i])
                i += 1
        self.push(speaker, buf)

    def insert(self, item):
        if item.get("strong"):  # one bold scene, text only
            self.events.append({"speaker": item["speaker"], "text": item["text"], "strong": True})
            return
        if not item.get("images"):
            self.markdown(item["speaker"], item["text"])
            return
        images = []
        for image in item["images"]:
            target = self.media / Path(image["src"]).name
            if target.exists():
                fail(f"duplicate image name: {target.name}")
            shutil.copyfile(self.spec_dir / image["src"], target)
            images.append({"src": f"media/{target.name}", "alt": image["alt"]})
        self.events.append({"speaker": item["speaker"], "text": item["text"], "images": images})


def main():
    session_arg, start, end, spec_path, out_dir, option = sys.argv[1:]
    start, end = local_time(start, "from"), local_time(end, "until")
    spec_path, out_dir = Path(spec_path), Path(out_dir)
    spec = load_spec(spec_path)
    try:
        session = claude_session_list.resolve_session(session_arg)
    except claude_session_list.SessionResolutionError as e:
        fail(str(e))
    said = list(utterances(session["path"], start, end))
    if not said:
        fail("no utterances in the range. Next: widen <from> and <until>")
    if option == "--dry-run":
        for t, is_user, text in said:
            print(t.strftime("%Y-%m-%d %H:%M:%S"), spec["user_speaker" if is_user else "assistant_speaker"],
                  re.sub(r"\s+", " ", text)[:60], sep="\t")
        print(f"claude_session_to_platon.py: {len(said)} utterances (dry run). Next: adjust the range, then run without --dry-run", file=sys.stderr)
        return
    timed = [(local_time(x["before"], "inserts.before"), x) for x in spec["inserts"] if x["before"] != "end"]
    last = [x for x in spec["inserts"] if x["before"] == "end"]
    writer = Writer(spec, spec_path.parent, out_dir)
    for t, is_user, text in said:
        while timed and timed[0][0] <= t:
            writer.insert(timed.pop(0)[1])
        if is_user:
            writer.user(text)
        else:
            writer.markdown(spec["assistant_speaker"], text)
    for item in [x for _, x in timed] + last:
        writer.insert(item)
    data = {k: spec[k] for k in ("title", "date_label", "summary", "provenance")}
    data.update(decisions=[], events=writer.events)
    with open(out_dir / "input.json", "x", encoding="utf-8") as f:
        json.dump(data, f, ensure_ascii=False, indent=1)
        f.write("\n")
    print(f"claude_session_to_platon.py: {len(said)} utterances, {len(writer.events)} events, {len(list(writer.media.iterdir()))} images. "
          f"Next: check {out_dir}/input.json for secrets, then run scripts/build.py of the platon repository", file=sys.stderr)


if __name__ == "__main__":
    main()
