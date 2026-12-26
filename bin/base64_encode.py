"""Encode text from stdin to base64, one line in, one line out.

Called only through base64_encode.sh, which validates the arguments.
Each stdin line (its trailing newline stripped, UTF-8 encoded) is base64
encoded and printed as one stdout line, so output lines correspond 1:1 to
input lines and the result pipes cleanly into base64_decode.sh.
"""
import base64
import os
import sys


def main():
    if len(sys.argv) != 1:
        print(f"base64_encode.py: unexpected argument: {sys.argv[1]}", file=sys.stderr)
        sys.exit(1)

    for raw in sys.stdin:
        line = raw.rstrip("\n")
        encoded = base64.b64encode(line.encode("utf-8")).decode("ascii")
        print(encoded)


if __name__ == "__main__":
    try:
        main()
    except BrokenPipeError:
        os.dup2(os.open(os.devnull, os.O_WRONLY), sys.stdout.fileno())
        sys.exit(1)
