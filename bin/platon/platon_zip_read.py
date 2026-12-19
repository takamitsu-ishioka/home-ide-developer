import datetime, json, re, sys, zipfile
from pathlib import Path

cmd, store, fmt = sys.argv[1], Path(sys.argv[2]), sys.argv[-1]
say = lambda m: print(f"platon_zip_{cmd}: {m}", file=sys.stderr)
flat = lambda s: " ".join(str(s).split())


def out(rows, cols):
    if fmt == "json":
        print(json.dumps([dict(zip(cols, r)) for r in rows], ensure_ascii=False, indent=1))
    else:
        print("\t".join(cols))
        for r in rows:
            print("\t".join(flat(c) for c in r))


docs = []
for p in store.glob("*.zip"):
    try:
        with zipfile.ZipFile(p) as z:
            n = min((n for n in z.namelist() if n.rsplit("/", 1)[-1] == "replay.json"), key=len)
            j = json.loads(z.read(n))
    except (ValueError, OSError, zipfile.BadZipFile) as e:
        say(f"cannot read {p.name}: {e}")
        continue
    docs.append((datetime.datetime.fromtimestamp(p.stat().st_mtime), p.name, j))
docs.sort(key=lambda d: d[0], reverse=True)

if cmd == "list":
    # A newer version may rewrite tables and marks for speech, so compare only the
    # first 40 letters of each message, marks left out.
    key = lambda s: re.sub(r"\W|_", "", str(s))[:40]
    texts = [{key(e.get("text", "")) for e in j.get("events", [])} - {""} for _, _, j in docs]
    rows = []
    for i, (t, name, j) in enumerate(docs):
        inside = next((docs[k][1] for k in range(i)
                       if texts[i] and len(texts[i] & texts[k]) >= 0.8 * len(texts[i])), "")
        rows.append((t.strftime("%Y-%m-%d %H:%M"), j.get("title", ""), len(j.get("events", [])),
                     inside, name, j.get("summary", "")))
    out(rows, ("date", "title", "messages", "contained_in", "zip", "summary"))
    say(f"{len(rows)} dialogues")
    say("Next: platon_zip_search.sh <store_dir> <word> tsv")
else:
    word = sys.argv[3]
    rows = []
    for t, name, j in docs:
        for k, e in enumerate(j.get("events", []), 1):
            s = flat(e.get("text", ""))
            at = s.casefold().find(word.casefold())
            if at >= 0:
                rows.append((t.strftime("%Y-%m-%d %H:%M"), j.get("title", ""), k, e.get("speaker", ""),
                             s[max(0, at - 40):at + len(word) + 80], name))
    out(rows, ("date", "title", "message", "speaker", "text", "zip"))
    say(f"{len(rows)} messages hold the word")
    say("Next: open index.html in the zip to read the whole dialogue")
    sys.exit(0 if rows else 1)
