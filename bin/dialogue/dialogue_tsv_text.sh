#!/bin/bash
# Show TSV lines from dialogue_md_tsv.sh (stdin) as readable text (stdout):
# a heading "timestamp source speaker", then the text with \n, \t and \\
# turned back into a newline, a tab and \. Use it after grep.
set -euo pipefail
B="$(basename "$0")"; D="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
usage() {
  { echo "$B: $1"; echo "usage: $B < lines.tsv"
    echo "example: grep -h 急がば回れ _logs/*.tsv | $B"
    echo; awk 'NR>1 && /^#/{sub(/^# ?/,""); print; next} NR>1{exit}' "$0"; } >&2
  exit 2
}
[ "$#" -eq 0 ] || usage "No arguments are taken"
exec python3 -I -c '
import re, sys
for line in sys.stdin:
    f = line.rstrip("\n").split("\t", 3)
    if len(f) != 4: continue
    text = re.sub(r"\\(.)", lambda m: {"n": "\n", "t": "\t"}.get(m.group(1), m.group(1)), f[3])
    print("## %s %s %s\n%s\n" % (f[0], f[1], f[2], text))
'
