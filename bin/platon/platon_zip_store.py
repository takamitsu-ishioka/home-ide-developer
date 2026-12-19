import hashlib, os, shutil, sys, zipfile
from pathlib import Path

src, store = Path(sys.argv[1]), Path(sys.argv[2])
dry = len(sys.argv) == 4
say = lambda m: print(f"platon_zip_store: {m}", file=sys.stderr)


def digest(p):
    return hashlib.sha256(p.read_bytes()).hexdigest()


say(f"from {src}  to {store}{'  (dry run)' if dry else ''}")
have = {digest(p) for p in store.glob("*.zip")} if store.is_dir() else set()
taken = {p.name for p in store.glob("*.zip")} if store.is_dir() else set()
new = same = other = 0
for p in sorted(src.rglob("*.zip")):
    try:
        with zipfile.ZipFile(p) as z:
            ok = any(n.rsplit("/", 1)[-1] == "replay.json" for n in z.namelist())
    except (zipfile.BadZipFile, OSError) as e:
        say(f"skipped, cannot be read (still being saved?): {p}: {e}")
        other += 1
        continue
    if not ok:
        say(f"skipped, no replay.json: {p}")
        other += 1
        continue
    h = digest(p)
    if h in have:
        same += 1
        continue
    name = p.name if p.name not in taken else f"{p.stem}_{h[:8]}.zip"
    to = store / name
    if not dry:
        store.mkdir(parents=True, exist_ok=True)
        part = store / f".{name}.part"
        shutil.copy2(p, part)
        if digest(part) != h:
            part.unlink()
            sys.exit(f"platon_zip_store: copy differs from the source: {p}")
        os.replace(part, to)
        to.chmod(0o600)
    have.add(h)
    taken.add(name)
    new += 1
    print(to)
say(f"{new} new, {same} already stored, {other} skipped")
say("Next: platon_zip_list.sh <store_dir> tsv")
