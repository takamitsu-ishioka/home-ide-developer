"""Send one plain text e-mail through an SMTP relay (STARTTLS, verified).

Called only through smtp_message_send.sh, which validates the arguments and
puts SMTP_HOST, SMTP_PORT, SMTP_USER and SMTP_PASSWORD in the environment.
Arguments: <from> <to> <subject> <in_reply_to|NEW> <apply|dry-run> <confirm|no-confirm>
Stdin: the message text (UTF-8)
Stdout: one TSV line: sent_at, message_id, from, to, subject
"""
import datetime
import os
import re
import smtplib
import ssl
import sys
from email.headerregistry import Address
from email.message import EmailMessage
from email.utils import format_datetime, make_msgid, parseaddr


def stderr(message):
    print(message, file=sys.stderr)


def fail(message, next_step):
    stderr("Error: " + message)
    stderr("Next: " + next_step)
    sys.exit(1)


def address(text, label):
    name, addr = parseaddr(text)
    if not re.fullmatch(r"[^@\s,;<>]+@[^@\s,;<>]+\.[^@\s,;<>]+", addr) or "," in text:
        fail("<%s> is not one e-mail address: %r" % (label, text), "give exactly one address.")
    user, domain = addr.rsplit("@", 1)
    return Address(name, user, domain)


def ask(question):
    try:
        with open("/dev/tty", "r+") as tty:
            tty.write(question)
            tty.flush()
            return tty.readline().strip() in ("y", "Y")
    except OSError:
        fail("--confirm needs an interactive terminal.", "rerun from a terminal, or omit --confirm.")


def main():
    sender, to, subject, in_reply_to, mode, confirm = sys.argv[1:]
    text = sys.stdin.buffer.read().decode("utf-8").rstrip("\n")
    if not text.strip():
        fail("The message on stdin is empty.", "pipe the text to send into this script.")
    if re.search(r"[\x00-\x1f\x7f]", sender + to + subject + in_reply_to):
        fail("The arguments contain a line break or control character.", "remove it and retry.")
    if in_reply_to != "NEW" and not re.fullmatch(r"<[^<>\s]+@[^<>\s]+>", in_reply_to):
        fail("<in_reply_to> is neither NEW nor <id@host>.", "copy the Message-ID with its brackets.")

    message = EmailMessage()
    message["From"] = address(sender, "from")
    message["To"] = address(to, "to")
    message["Subject"] = subject
    now = datetime.datetime.now().astimezone()
    message["Date"] = format_datetime(now)
    message["Message-ID"] = make_msgid(domain=message["From"].addresses[0].domain)
    if in_reply_to != "NEW":
        message["In-Reply-To"] = in_reply_to
        message["References"] = in_reply_to
    # base64: an 8bit body may be re-encoded on the way, which breaks the DKIM signature.
    message.set_content(text + "\n", cte="base64")

    host, port = os.environ.get("SMTP_HOST", ""), os.environ.get("SMTP_PORT", "")
    stderr("=== smtp_message_send.sh ===")
    stderr("relay       : %s" % ("%s:%s" % (host, port) if mode == "apply" else "(not read in a dry run)"))
    stderr("from        : %s" % message["From"])
    stderr("to          : %s" % message["To"])
    stderr("subject     : %s" % subject)
    stderr("in_reply_to : %s" % ("(new mail)" if in_reply_to == "NEW" else in_reply_to))
    stderr("dry-run     : %s" % (mode == "dry-run"))
    stderr("text        :")
    for line in text.split("\n"):
        stderr("  | " + line)
    stderr("=" * 40)

    if mode == "dry-run":
        stderr("Dry run: nothing was sent.")
        stderr("Next: rerun without --dry-run to send.")
        return 0
    if confirm == "confirm" and not ask("Send this mail? [y/N] "):
        stderr("Aborted; nothing was sent.")
        stderr("Next: rerun when you are ready.")
        return 1

    try:
        with smtplib.SMTP(host, int(port), timeout=30) as smtp:
            smtp.starttls(context=ssl.create_default_context())
            smtp.login(os.environ["SMTP_USER"], os.environ["SMTP_PASSWORD"])
            smtp.send_message(message)
    except smtplib.SMTPAuthenticationError as error:
        fail("The relay refused the login (%s)." % error.smtp_code, "check SMTP_USER and SMTP_PASSWORD in .env.")
    except (smtplib.SMTPException, OSError, ValueError) as error:
        fail("Could not confirm the sending: %s" % error,
             "check the relay's activity log before retrying; a retry may send the mail twice.")

    print("\t".join([now.isoformat(timespec="seconds"), message["Message-ID"], str(message["From"]),
                     str(message["To"]), subject]))
    stderr("The relay accepted the mail. Acceptance is not delivery.")
    stderr("Next: check the recipient's mailbox, and the relay's activity log if it does not arrive.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
