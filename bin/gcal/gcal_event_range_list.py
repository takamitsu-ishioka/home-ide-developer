"""Called by gcal_event_range_list.sh."""
import json
import sys
import urllib.parse
from datetime import date, datetime, timedelta

import gcal_api
from gcal_event_list import TIMEZONE, format_reminders, format_time_field, require_env

FIELDS = ("date", "start", "end", "last_date", "title", "location", "description", "reminders", "repeats", "id")


def fail(message: str) -> None:
    print(f"gcal_event_range_list.py: {message}", file=sys.stderr)
    sys.exit(1)


def row_of(event: dict) -> dict:
    day, start = format_time_field(event.get("start", {}))
    last, end = format_time_field(event.get("end", {}))
    if last and (not end or (end == "00:00" and last > day)):     # the end itself is not part of the event
        last = (date.fromisoformat(last) - timedelta(days=1)).isoformat()
    return dict(zip(FIELDS, (day, start, end, max(last, day), event.get("summary", ""), event.get("location", ""),
                             event.get("description", ""), ",".join(format_reminders(event)) or "none",
                             "yes" if event.get("recurringEventId") else "no", event.get("id", ""))))


def main() -> int:
    try:
        first = gcal_api.resolve_date(sys.argv[1])
    except ValueError:
        fail(f"invalid date: {sys.argv[1]!r} (expected TODAY, TOMORROW, or YYYY-MM-DD)")
    time_min = datetime.combine(first, datetime.min.time(), tzinfo=TIMEZONE)
    query = {
        "timeMin": time_min.isoformat(),
        "timeMax": (time_min + timedelta(days=int(sys.argv[2]))).isoformat(),
        "singleEvents": "true",
        "orderBy": "startTime",
        "maxResults": "250",
    }
    path, token, rows = gcal_api.events_path(require_env("GOOGLE_CALENDAR_ID")), require_env("GOOGLE_ACCESS_TOKEN"), []
    while True:
        try:
            result, _ = gcal_api.api_get(f"{path}?{urllib.parse.urlencode(query)}", token)
        except gcal_api.GcalApiError as e:
            fail(str(e))
        rows += [row_of(e) for e in result.get("items", []) if e.get("status") != "cancelled"]
        if not result.get("nextPageToken"):
            break
        query["pageToken"] = result["nextPageToken"]
    if sys.argv[3] == "json":
        print(json.dumps(rows, ensure_ascii=False))
    else:
        for row in rows:
            print("\t".join(" ".join(row[f].split()) for f in FIELDS))
    return 0


if __name__ == "__main__":
    sys.exit(main())
