# Try vault_keys_seal.sh with false keys and a stand-in terminal. Run: python3 tests/vault_keys_try.py
import os, pty, subprocess, sys, tempfile, glob
B = os.path.dirname(os.path.dirname(os.path.abspath(__file__))); T = tempfile.mkdtemp(); H = T + "/h"; P = "correct horse battery"
def put(p, s):
    os.makedirs(os.path.dirname(f"{H}/{p}"), exist_ok=True); open(f"{H}/{p}", "w").write(s)
os.makedirs(H + "/.gnupg", 0o700); put(".gnupg/random_seed", "o" * 600); os.makedirs(T + "/g", 0o700)
for p in (".ssh/config", ".ssh/id_x", "a/.env", "a/b c/.env.PROD", "and/x.keystore", "and/x.keystore.pass", "a/_token"): put(p, "KEY " + p)
for p in ("a/.env.template", "a/plain.txt", "no/.env", "a/node_modules/.env"): put(p, "x")
open(T + "/list", "w").write(".ssh\n.gnupg\n.missing\n-no\n")
def run(*typed):
    pid, fd = pty.fork()
    if pid == 0:
        os.environ.update(HOME=H, GNUPGHOME=H + "/.gnupg")  # gpg writes in the very folder that is packed
        os.execv(B + "/vault_keys_seal.sh", ["x", T + "/list", T + "/out"])
    said = b""; typed = list(typed)
    while True:
        try: d = os.read(fd, 4096)
        except OSError: break
        if not d: break
        said += d
        if typed and said.rstrip().endswith((b"[y/N]", b"more):", b"again:")): os.write(fd, (typed.pop(0) + "\n").encode()); said += b"\n"
    return os.waitstatus_to_exitcode(os.waitpid(pid, 0)[1]), said.decode()
def ok(w, c):
    print(("ok   " if c else "NG   ") + w); c or sys.exit(1)
out = lambda: glob.glob(T + "/out/*")
ok("no: nothing written", run("n")[0] == 1 and not out())
ok("too short: nothing written", run("y", "short")[0] == 1 and not out())
ok("they differ: nothing written", run("y", P, P + "x")[0] == 1 and not out())
r, s = run("y", P, P); ok("sealed", r == 0 and len(out()) == 1); ok("the passphrase and the keys are not shown", P not in s and "KEY" not in s)
ok("only the owner can read it", os.stat(out()[0]).st_mode & 0o77 == 0)
os.makedirs(T + "/x"); env = {**os.environ, "GNUPGHOME": T + "/g"}
o = lambda p: subprocess.run(f"gpg --batch -q --pinentry-mode loopback --passphrase '{p}' -d {out()[0]} | tar -xf - -C {T}/x", shell=True, env=env, stderr=subprocess.DEVNULL)
o("wrong passphrase!"); ok("a wrong passphrase opens nothing", not os.listdir(T + "/x")); o(P)
got = sorted(os.path.relpath(os.path.join(d, f), T + "/x") for d, _, fs in os.walk(T + "/x") for f in fs if not d.endswith(".gnupg"))
ok("what comes out is every key, and only keys", got == sorted([".ssh/config", ".ssh/id_x", "a/.env", "a/b c/.env.PROD", "and/x.keystore", "and/x.keystore.pass", "a/_token"]) and all(open(f"{T}/x/{p}").read() == "KEY " + p for p in got))
print("all ok")
