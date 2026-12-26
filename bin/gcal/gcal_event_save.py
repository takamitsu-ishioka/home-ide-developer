"""Called by gcal_event_save.sh."""
import json
import re
import sys
from datetime import date, timedelta

import gcal_api
from gcal_event_add import TIMEZONE, build_reminders
from gcal_event_list import require_env

WHEN = ("date", "last_date", "start", "end")
TEXT = {"title": "summary", "location": "location", "description": "description"}


def fail(message: str) -> None:
    print(f"gcal_event_save.py: {message}", file=sys.stderr)
    sys.exit(1)


def times(date_text: str, last_text: str, start: str, end: str) -> dict:
    first, last = date.fromisoformat(date_text), date.fromisoformat(last_text)
    if last < first:
        raise ValueError("last_date is before date")
    if not start and not end:                       # Google wants the day after the last one
        dates = first.isoformat(), (last + timedelta(days=1)).isoformat()
        return {k: {"date": d, "dateTime": None, "timeZone": None} for k, d in zip(("start", "end"), dates)}
    if not all(re.fullmatch(r"([01]\d|2[0-3]):[0-5]\d", t) for t in (start, end)):
        raise ValueError("start and end must both be HH:MM, or both empty")
    if end == "00:00":
        last += timedelta(days=1)
    begin, finish = f"{first}T{start}:00", f"{last}T{end}:00"
    if finish <= begin:
        raise ValueError("end is not after start")
    return {k: {"date": None, "dateTime": t, "timeZone": TIMEZONE} for k, t in (("start", begin), ("end", finish))}


def body_of(given: dict, new: bool) -> dict:
    unknown = set(given) - {*WHEN, *TEXT, "reminder"}
    if unknown or not given or not all(isinstance(v, str) for v in given.values()):
        raise ValueError(f"unknown, missing or non-text items: {sorted(unknown)}")
    if new and not {*WHEN, "title", "reminder"} <= set(given):
        raise ValueError("a new event needs title, reminder, " + ", ".join(WHEN))
    body = {TEXT[k]: v for k, v in given.items() if k in TEXT}
    if any(k in given for k in WHEN):
        if not all(k in given for k in WHEN):
            raise ValueError("give all of " + ", ".join(WHEN))
        body.update(times(*(given[k] for k in WHEN)))
    if "reminder" in given:
        body["reminders"] = build_reminders(given["reminder"])
    return body


def main() -> int:
    event_id, dry_run = sys.argv[1], "--dry-run" in sys.argv[2:]
    try:
        body = body_of(json.load(sys.stdin), event_id == "NEW")
    except (ValueError, AttributeError) as e:
        fail(f"invalid input: {e}")
    calendar, token = require_env("GOOGLE_CALENDAR_ID"), require_env("GOOGLE_ACCESS_TOKEN")
    print(f"calendar: {calendar}\nevent_id: {event_id}\nwrite: {json.dumps(body, ensure_ascii=False)}", file=sys.stderr)
    if dry_run:
        print("[dry-run] nothing was written", file=sys.stderr)
        return 0
    try:
        if event_id == "NEW":
            event, _ = gcal_api.api_post(gcal_api.events_path(calendar), token, body)
        else:
            event, _ = gcal_api.api_patch(gcal_api.event_path(calendar, event_id), token, body)
    except gcal_api.GcalApiError as e:
        fail(str(e))
    print(event.get("id", ""))
    return 0


if __name__ == "__main__":
    sys.exit(main())
