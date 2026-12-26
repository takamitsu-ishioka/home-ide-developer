"""Generate one random password per login name read from stdin.

Called only through password_random_generate.sh, which validates the
arguments. Reads login names one per line from stdin, generates a random
password of the given length for each, and prints
"<login name><spaces><password>" with the password column aligned to the
longest login name, so the output pastes cleanly into a note or a
.env file.

The character set excludes shell metacharacters (so a password can sit
inside a double-quoted .env value without special quoting) and visually
ambiguous characters (0/O, 1/l/I), using secrets.choice for randomness.
"""
import os
import secrets
import sys

# $, `, ", \ はシェルのダブルクオート内で特別な意味を持つため除外。
# 0/O, 1/l/I は見分けにくいため除外。
ALPHABET = (
    "ABCDEFGHJKLMNPQRSTUVWXYZ"
    "abcdefghijkmnpqrstuvwxyz"
    "23456789"
    "-_."
)


def generate(length):
    return "".join(secrets.choice(ALPHABET) for _ in range(length))


def main():
    if len(sys.argv) != 2:
        print("password_random_generate.py: wrong number of arguments", file=sys.stderr)
        sys.exit(1)

    try:
        length = int(sys.argv[1])
    except ValueError:
        print(f"password_random_generate.py: length is not an integer: {sys.argv[1]}", file=sys.stderr)
        sys.exit(1)
    if length <= 0:
        print(f"password_random_generate.py: length must be positive: {length}", file=sys.stderr)
        sys.exit(1)

    names = [line.rstrip("\n") for line in sys.stdin]
    if not names:
        return

    column_width = max(len(name) for name in names) + 1
    for name in names:
        password = generate(length)
        print(f"{name:<{column_width}}{password}")


if __name__ == "__main__":
    try:
        main()
    except BrokenPipeError:
        os.dup2(os.open(os.devnull, os.O_WRONLY), sys.stdout.fileno())
        sys.exit(1)
