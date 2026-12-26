"""Decode base64 text from stdin, one line in, one line out.

Called only through base64_decode.sh, which validates the arguments.
Each stdin line must be correctly padded, standard base64 (the plain
counterpart of base64_encode.sh; use base64_decode_lenient.sh instead for
data that may have lost its '=' padding, such as values pulled out of
someone else's config file). Decoded bytes are written raw, so arbitrary
binary data round-trips correctly; a line that fails to decode is reported
on stderr with its line number and skipped.
"""
import base64
import os
import sys


def main():
    if len(sys.argv) != 1:
        print(f"base64_decode.py: unexpected argument: {sys.argv[1]}", file=sys.stderr)
        sys.exit(1)

    had_error = False
    out = sys.stdout.buffer
    for lineno, raw in enumerate(sys.stdin, start=1):
        token = raw.rstrip("\n")
        try:
            decoded = base64.b64decode(token, validate=True)
        except Exception as error:
            print(f"base64_decode.py: line {lineno}: decode error: {error}", file=sys.stderr)
            had_error = True
            continue
        out.write(decoded)
        out.write(b"\n")

    out.flush()
    if had_error:
        print("base64_decode.py: some lines failed to decode; see stderr above.", file=sys.stderr)
        sys.exit(1)


if __name__ == "__main__":
    try:
        main()
    except BrokenPipeError:
        os.dup2(os.open(os.devnull, os.O_WRONLY), sys.stdout.fileno())
        sys.exit(1)
