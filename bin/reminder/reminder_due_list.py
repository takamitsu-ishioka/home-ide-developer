"""Implementation for reminder_due_send.sh; do not run directly.

Arguments: <yyyy-mm-dd HH:MM> <rules.tsv> <sent.tsv>
Stdout: the messages due at that time and not yet sent that day, one per line.
"""
import re
import sys
from datetime import datetime
from pathlib import Path


def fail(message):
    print(f"reminder_due_list.py: {message}", file=sys.stderr)
    raise SystemExit(1)


def main():
    at, rules, sent_path = sys.argv[1], Path(sys.argv[2]), Path(sys.argv[3])
    try:
        now = datetime.strptime(at, "%Y-%m-%d %H:%M")
    except ValueError:
        fail(f"expected 'yyyy-mm-dd HH:MM', got {at!r}")
    day, clock = now.strftime("%Y-%m-%d"), now.strftime("%H:%M")
    sent = set()
    if sent_path.exists():
        for line in sent_path.read_text(encoding="utf-8").splitlines():
            sent_day, _, message = line.partition("\t")
            if sent_day == day:
                sent.add(message)
    for number, line in enumerate(rules.read_text(encoding="utf-8").splitlines(), 1):
        if not line.strip() or line.startswith("#"):
            continue
        cells = line.split("\t")
        if len(cells) != 5:
            fail(f"{rules.name} line {number}: expected 5 tab-separated columns, got {len(cells)}")
        start, end, weekdays, weeks, message = cells
        if not all(re.fullmatch(r"([01]\d|2[0-3]):[0-5]\d", t) for t in (start, end)) or start >= end:
            fail(f"{rules.name} line {number}: bad time range {start}-{end}")
        if weeks == "-":  # one date instead of a weekday pattern
            try:
                today = datetime.strptime(weekdays, "%Y-%m-%d").date() == now.date()
            except ValueError:
                fail(f"{rules.name} line {number}: bad date {weekdays!r}")
        else:
            if not re.fullmatch(r"[1-7]+", weekdays) or not re.fullmatch(r"[1-5]+", weeks):
                fail(f"{rules.name} line {number}: bad weekdays or weeks")
            nth = (now.day - 1) // 7 + 1
            today = str(now.isoweekday()) in weekdays and str(nth) in weeks
        if not message.strip():
            fail(f"{rules.name} line {number}: empty message")
        if today and start <= clock < end and message not in sent:
            print(message)


if __name__ == "__main__":
    main()
