"""Decode base64 text from stdin, auto-padding missing '=' characters.

Called only through base64_decode_lenient.sh, which validates the arguments.
Reads one base64 token per line from stdin. For each line, pads it to a
multiple of 4 characters with '=' if short, decodes it, and prints the
result to stdout as a Python bytes repr() (e.g. b'\\x16&V7...'), so the
output is always exactly one safe text line regardless of what the decoded
bytes contain.
"""
import base64
import os
import sys


def main():
    if len(sys.argv) != 1:
        print(f"base64_decode_lenient.py: unexpected argument: {sys.argv[1]}", file=sys.stderr)
        sys.exit(1)

    had_error = False
    for lineno, raw in enumerate(sys.stdin, start=1):
        token = raw.rstrip("\n")
        if token == "":
            print(repr(b""))
            continue
        padded = token + "=" * (-len(token) % 4)
        try:
            decoded = base64.b64decode(padded)
        except Exception as error:
            print(f"base64_decode_lenient.py: line {lineno}: decode error: {error}", file=sys.stderr)
            had_error = True
            print(repr(b""))
            continue
        print(repr(decoded))

    if had_error:
        print("base64_decode_lenient.py: some lines failed to decode; see stderr above.", file=sys.stderr)
        sys.exit(1)


if __name__ == "__main__":
    try:
        main()
    except BrokenPipeError:
        os.dup2(os.open(os.devnull, os.O_WRONLY), sys.stdout.fileno())
        sys.exit(1)
