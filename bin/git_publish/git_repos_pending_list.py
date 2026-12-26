"""List what each repository has not pushed. Called only by git_repos_pending_list.sh.

stdin: tsv of git_local_repos_list.sh (path, name, branch, remote_url). stdout: tsv or json.
"""
import json, re, subprocess, sys
from concurrent.futures import ThreadPoolExecutor

COLUMNS = ["path", "visibility", "branch", "ahead", "behind", "changed", "new", "note"]


def run(args, cwd=None, seconds=40):
    try:
        r = subprocess.run(args, cwd=cwd, capture_output=True, text=True, timeout=seconds, stdin=subprocess.DEVNULL)
        return r.stdout.rstrip("\n") if r.returncode == 0 else None
    except (subprocess.TimeoutExpired, OSError):
        return None


def look(line):
    path, _, branch, url = (line.rstrip("\n").split("\t") + [""] * 4)[:4]
    row = dict.fromkeys(COLUMNS, "")
    row.update(path=path, branch=branch)
    notes = []
    files = (run(["git", "status", "--porcelain"], path) or "").splitlines()
    row["new"] = sum(f.startswith("??") for f in files)
    row["changed"] = len(files) - row["new"]
    if not url:
        row["note"] = "no remote"
        return row
    m = re.search(r"github\.com[:/](.+?)(?:\.git)?$", url)
    if m:
        row["visibility"] = (run(["gh", "repo", "view", m[1], "--json", "visibility", "-q", ".visibility"]) or "unknown").lower()
    if run(["git", "fetch", "-q"], path) is None:
        notes.append("could not fetch")
    counts = run(["git", "rev-list", "--left-right", "--count", "HEAD...@{u}"], path)
    if counts:
        row["ahead"], row["behind"] = map(int, counts.split())
    else:
        notes.append("no upstream branch")
    row["note"] = ", ".join(notes)
    return row


def main(form):
    with ThreadPoolExecutor(8) as pool:
        rows = list(pool.map(look, [l for l in sys.stdin if l.strip()]))
    rows = [r for r in rows if any(r[k] for k in ("ahead", "behind", "changed", "new", "note"))]
    if form == "json":
        print(json.dumps(rows, ensure_ascii=False, indent=2))
    else:
        print("\t".join(COLUMNS))
        for r in rows:
            print("\t".join(str(r[c]) for c in COLUMNS))


main(sys.argv[1])
