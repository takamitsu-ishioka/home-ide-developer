#!/bin/bash
# Open a URL in Windows Chrome from WSL, via cmd.exe's `start` (not
# PowerShell -- CLAUDE.md says avoid Windows-specific tools where possible,
# and cmd.exe is sufficient here). If Chrome is already running, this opens
# a new tab in the existing process instead of starting a second one --
# that's just what `start chrome <url>` does, no special flag needed.
set -euo pipefail

BASENAME="$(basename "$0")"

usage() {
  {
    echo "$BASENAME: $1"
    echo "usage: $BASENAME <url>"
    echo "example: $BASENAME https://example.com"
    echo
    awk 'NR>1 && /^#/{sub(/^# ?/,""); print; next} NR>1{exit}' "$0"
  } >&2
}

if [ "$#" -ne 1 ]; then
  usage "Wrong number of arguments"
  exit 1
fi

url="$1"

# Windows Chrome cannot resolve WSL's Linux paths such as /home/developer/….
# Convert an existing absolute or relative path to a file URL through the WSL
# UNC share. Relative paths are resolved from the caller's current directory.
# wslpath -m produces //wsl.localhost/<distro>/…, so prefixing it with
# "file:" yields file://wsl.localhost/<distro>/….
if [[ "$url" != *://* ]] && [ -e "$url" ]; then
  local_path="$(realpath "$url")"
  url="file:$(wslpath -m "$local_path")"
fi

if ! command -v cmd.exe >/dev/null 2>&1; then
  echo "$BASENAME: cmd.exe not found -- this only works inside WSL with interop enabled" >&2
  exit 1
fi

# cmd.exe parses the command line itself: an unquoted & splits the command
# (a Gmail compose URL with &su=…&body=… was cut at the first &), and %NAME%
# expands environment variables. Escape cmd's special characters with ^, and
# put ^ right after each % so that no variable name can match. cmd removes
# the ^ before Chrome sees the URL.
esc="${url//^/^^}"
for c in '&' '|' '<' '>' '(' ')'; do
  esc="${esc//"$c"/^$c}"
done
esc="${esc//%/%^}"

if ! cmd.exe /c start chrome "$esc" >/dev/null 2>&1; then
  echo "$BASENAME: failed to open $url in Chrome (cmd.exe returned non-zero)" >&2
  echo "Next: check that Chrome is installed on Windows and that WSL interop works (cmd.exe /c ver)" >&2
  exit 1
fi
echo "$BASENAME: opened $url in Chrome" >&2
