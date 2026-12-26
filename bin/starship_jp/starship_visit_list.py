"""Pick visits by people from the access log of www.starship.jp. Called only by starship_visit_watch.sh.

stdin: the log from byte <offset>. Reads the visits already known and the addresses to ignore.
stdout: the message to send (empty if none). Writes the new visits and the next offset to the two <new_*> files.
"""
import re, socket, sys
from concurrent.futures import ThreadPoolExecutor
from datetime import datetime, timedelta, timezone

JST = timezone(timedelta(hours=9))
QUIET = timedelta(seconds=60)      # a page has finished loading when nothing came for this long
LONG = timedelta(minutes=3)        # but do not wait longer than this for one that keeps reading
SAME = timedelta(minutes=30)       # the same address within this time is the same visit
WHOLE = 60                         # a person's browser reads about 70 files; robots stop near 40
ROBOT = re.compile(r"bot|crawl|spider|ahrefs|semrush|amazonaws|googleusercontent|google\.com$|azure|msn\.com$|acedatacenter|"
                   r"\.ip-[\d-]+\.|ovh|hetzner|your-server|digitalocean|linode|contabo|vultr|vs\.sakura|proxy|scan", re.I)
LINES = [("nuro.jp", "NURO 光"), ("panda-world.ne.jp", "ソフトバンクのスマホ"), ("bbtec.net", "ソフトバンク"), ("spmode.ne.jp", "ドコモのスマホ"),
         ("au-net.ne.jp", "au のスマホ"), ("dion.ne.jp", "au ひかり"), ("ocn.ne.jp", "OCN"), ("plala.or.jp", "ぷらら"), ("so-net.ne.jp", "ソネット"),
         ("asahi-net.or.jp", "ASAHI ネット"), ("eonet.ne.jp", "eo 光"), ("commufa.jp", "コミュファ光"), ("jcom.ne.jp", "J:COM"), ("zaq.ne.jp", "J:COM"),
         ("biglobe.ne.jp", "BIGLOBE"), ("nifty.com", "ニフティ"), ("vectant.ne.jp", "アルテリア"), ("rakuten.ne.jp", "楽天")]


def host_of(ip):
    try:
        return socket.gethostbyaddr(ip)[0].lower()
    except OSError:
        return "-"


def kind_of(host, hits):
    if ROBOT.search(host):
        return "robot"
    if host.endswith(".jp") or host.endswith(".bbtec.net") or host.endswith(".nifty.com"):
        return "domestic"
    return "unknown" if hits >= WHOLE else "robot"


def line_name(host):
    for end, name in LINES:
        if host.endswith("." + end):
            return name
    if host == "-":
        return "回線の名前は不明"
    parts = host.split(".")
    second = len(parts) > 2 and parts[-1] == "jp" and parts[-2] in ("ne", "co", "or", "ac", "go", "ad", "gr", "ed", "lg")
    return ".".join(parts[-3 if second else -2:])


def main(offset, known_file, ignore_file, now, new_visits_file, new_offset_file):
    offset, now = int(offset), datetime.fromisoformat(now).replace(tzinfo=JST)
    with open(ignore_file, encoding="utf-8") as f:
        ignored = {l.split("\t")[0].strip() for l in f if l.strip() and not l.startswith("#")}
    known = {}                     # address -> times of its visits by a person
    with open(known_file, encoding="utf-8") as f:
        for l in f:
            at, ip, _, kind, _ = l.rstrip("\n").split("\t")
            known.setdefault(ip, []).append((datetime.fromisoformat(at), kind))
    groups, place = [], offset     # one group: [address, first, last, hits, asked, byte where it starts]
    latest = {}
    for raw in sys.stdin.buffer:
        start, place = place, place + len(raw)
        if not raw.endswith(b"\n"):    # half a line: next time
            place = start
            break
        m = re.match(r'(\S+) \S+ \S+ \[([^\]]+)\] "(\S+) (\S+)', raw.decode("utf-8", "replace"))
        if not m or m[1] in ignored:
            continue
        at = datetime.strptime(m[2], "%d/%b/%Y:%H:%M:%S %z").astimezone(JST)
        g = latest.get(m[1])
        if not g or at - g[2] > SAME:
            g = latest[m[1]] = [m[1], at, at, 0, False, start]
            groups.append(g)
        g[2] = at
        g[3] += 1
        g[4] |= m[3] == "POST" and m[4] == "/api/"      # sent by the page's own script, so a browser ran it
    waiting = [g for g in groups if now - g[2] < QUIET and now - g[1] < LONG]
    done = [g for g in groups if g not in waiting and g[4] and not any(abs(g[1] - t) <= SAME for t, _ in known.get(g[0], []))]
    with ThreadPoolExecutor(20) as pool:
        hosts = list(pool.map(host_of, [g[0] for g in done]))
    new, told = [], []
    for g, host in zip(done, hosts):
        kind = kind_of(host, g[3])
        times = known.setdefault(g[0], [])
        nth = 1 + sum(k != "robot" for _, k in times)
        times.append((g[1], kind))
        new.append("\t".join([g[1].isoformat(), g[0], host, kind, str(g[3])]) + "\n")
        if kind != "robot":
            day = "" if g[1].date() == now.date() else "%d/%d " % (g[1].month, g[1].day)
            told.append("%s%s　%s（%s）\n%s" % (day, g[1].strftime("%H:%M"), line_name(host), "国内" if kind == "domestic" else "海外・不明",
                                             "初めての人です" if nth == 1 else "同じ回線から %d 回目です" % nth))
    with open(new_visits_file, "w", encoding="utf-8") as f:
        f.writelines(new)
    with open(new_offset_file, "w") as f:
        f.write("%d\n" % min([g[5] for g in waiting] + [place]))
    if told:
        print("履歴サイトに訪問がありました\n" + "\n".join(told))


if __name__ == "__main__":
    main(*sys.argv[1:])
