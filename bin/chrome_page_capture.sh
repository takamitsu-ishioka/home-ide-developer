#!/usr/bin/env bash
# Save a picture of a page as Windows Chrome draws it. Only looks: no window opens, nothing is clicked.
# <page> is a URL, or an existing HTML file. <width> and <height> are pixels. <output_png> must not exist yet.
# Uses a fresh, signed-out Chrome profile in a temporary Windows folder, removed afterwards,
# so pages that need your sign-in show their signed-out form.
# Waits up to 4 seconds of page time, so that a page that fetches its content can fill in.
set -euo pipefail

NAME="$(basename "${BASH_SOURCE[0]}")"
usage() {
  { echo "$NAME: $1"
    echo "usage: $NAME <page> <width> <height> <output_png>"
    echo "example: $NAME http://127.0.0.1:8950/ 1300 700 page.png"
    awk 'NR==1{next} /^#/{sub(/^# ?/, ""); print; next} {exit}' "${BASH_SOURCE[0]}"; } >&2
  exit 1
}
[ "$#" -eq 4 ] || usage "Wrong number of arguments"
page="$1"; width="$2"; height="$3"; output="$4"
[[ "$width" =~ ^[1-9][0-9]*$ && "$height" =~ ^[1-9][0-9]*$ ]] || usage "Width and height must be numbers: $width $height"
[ ! -e "$output" ] || usage "Already exists: $output"
[ -d "$(dirname "$output")" ] || usage "No such folder: $(dirname "$output")"
if [[ "$page" != *://* ]]; then
  [ -f "$page" ] || usage "Neither a URL nor a file: $page"
  page="file:$(wslpath -m "$(realpath "$page")")"
fi
output="$(realpath "$output")"

windows_folder() { (cd /mnt/c && wslpath "$(cmd.exe /c "echo %$1%" 2>/dev/null | tr -d '\r')"); }
chrome="$(windows_folder ProgramFiles)/Google/Chrome/Application/chrome.exe"
if [ ! -x "$chrome" ]; then
  echo "$NAME: Chrome not found: $chrome" >&2
  echo "Next: install Chrome on Windows, or correct the path in this script." >&2
  exit 1
fi
work="$(mktemp -d "$(windows_folder TEMP)/chrome_page_capture.XXXXXX")"
trap 'sleep 1; rm -rf "$work" || echo "$NAME: could not remove $work" >&2' EXIT

echo "$NAME: read $page, ${width}x${height}, write $output" >&2
work_windows="$(wslpath -w "$work")"
(cd "$work" && timeout 40 "$chrome" --headless --disable-gpu --no-first-run --user-data-dir="$work_windows\\profile" \
  --window-size="$width,$height" --virtual-time-budget=4000 --screenshot="$work_windows\\page.png" "$page" >/dev/null 2>&1) || true
for _ in 1 2 3 4 5 6; do [ -s "$work/page.png" ] && break; sleep 0.5; done
if [ ! -s "$work/page.png" ]; then
  echo "$NAME: Chrome made no picture of $page" >&2
  echo "Next: check that the page opens in Chrome." >&2
  exit 1
fi
cp "$work/page.png" "$output"; chmod 644 "$output"
echo "$NAME: wrote $output" >&2
