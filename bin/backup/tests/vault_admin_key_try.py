# Try vault_admin_key_move.sh and vault_admin_open.sh against an sshd of our own on 127.0.0.1. Run: python3 tests/vault_admin_key_try.py
import os, pty, select, subprocess, sys, tempfile, getpass, socket, time
B = os.path.dirname(os.path.dirname(os.path.abspath(__file__))); T = tempfile.mkdtemp(); P = "five easy words to type"
sh = lambda c: subprocess.run(c, shell=True, capture_output=True, text=True)
s = socket.socket(); s.bind(("127.0.0.1", 0)); port = s.getsockname()[1]; s.close()
os.makedirs(T + "/usb/photos"); os.makedirs(T + "/bin"); open(T + "/usb/photos/a", "w").write("a")
sh(f"ssh-keygen -q -t ed25519 -N '' -f {T}/key; ssh-keygen -q -t ed25519 -N '' -f {T}/hostkey; cp {T}/key.pub {T}/auth; chmod 600 {T}/auth")
open(T + "/sshd", "w").write(f"Port {port}\nListenAddress 127.0.0.1\nHostKey {T}/hostkey\nAuthorizedKeysFile {T}/auth\nPidFile {T}/pid\nStrictModes no\nUsePAM no\nPasswordAuthentication no\n")
d = subprocess.Popen(["/usr/sbin/sshd", "-D", "-f", T + "/sshd", "-E", T + "/log"]); time.sleep(0.5)
open(T + "/known", "w").write(f"[127.0.0.1]:{port} " + open(T + "/hostkey.pub").read())
open(T + "/conf", "w").write(f"Host v\n HostName 127.0.0.1\n Port {port}\n User {getpass.getuser()}\n UserKnownHostsFile {T}/known\n IdentityFile {T}/key\n IdentitiesOnly yes\n")
open(T + "/bin/ssh", "w").write(f'#!/bin/bash\n[ "$1" = -F ] && exec /usr/bin/ssh "$@"; exec /usr/bin/ssh -F {T}/conf "$@"\n'); os.chmod(T + "/bin/ssh", 0o755)
def run(cmd, *typed):
    typed = list(typed); pid, fd = pty.fork()
    if pid == 0:
        os.environ["PATH"] = T + "/bin:" + os.environ["PATH"]; os.execv(cmd[0], cmd)
    said = new = b""
    code = None; end = time.time() + 12
    while True:  # an open connection keeps the terminal: the end is when the program ends, not when the terminal closes
        if not select.select([fd], [], [], 0.2)[0]:
            if code is not None: break
            p, st = os.waitpid(pid, os.WNOHANG)
            if p: code = os.waitstatus_to_exitcode(st)
            if time.time() > end: os.kill(pid, 9); os.waitpid(pid, 0); return 99, said.decode() + "\n(hung)"
            continue
        try: x = os.read(fd, 4096)
        except OSError: break
        if not x: break
        said += x
        new += x; last = new.rstrip().split(b"\n")[-1]
        if typed and (last.endswith((b"[y/N]", b"again:")) or b"passphrase" in last and last.endswith(b":")):
            os.write(fd, (typed.pop(0) + "\n").encode()); new = b""
    if code is None: code = os.waitstatus_to_exitcode(os.waitpid(pid, 0)[1])
    return code, said.decode()
def ok(w, c, s=""):
    print(("ok   " if c else "NG   ") + w + ("" if c else "\n" + s), flush=True)
    if not c: d.terminate(); sys.exit(1)
mv = [B + "/vault_admin_key_move.sh", "v", T + "/key", T + "/usb", T + "/sock"]; key = lambda: os.path.exists(T + "/key"); usb = lambda: sorted(os.listdir(T + "/usb"))
r, s = run(mv, "", ""); ok("an empty passphrase: stopped, the key stays, the memory as before", r and key() and usb() == ["photos"], s)
r, s = run(mv, P, P, "wrong words", "wrong words", "wrong words"); ok("a wrong passphrase at the login: the same", r and key() and usb() == ["photos"], s)
r, s = run(mv, P, P, P, "n"); ok("not deleted when he says no: the same", r and key() and usb() == ["photos"], s); sh(f"{T}/bin/ssh -S {T}/sock -O exit v")
r, s = run(mv, P, P, P, "y"); ok("moved: gone here, on the memory, what was there is untouched", r == 0 and not key() and usb() == ["photos", "vault_admin_key"] and open(T + "/usb/photos/a").read() == "a", s)
ok("the passphrase is not shown", P not in s)
ok("while open, no key is needed", sh(f"{T}/bin/ssh -S {T}/sock v echo hi").stdout == "hi\n"); sh(f"{T}/bin/ssh -S {T}/sock -O exit v")
ok("closed: no way in without the memory", sh(f"{T}/bin/ssh -o BatchMode=yes -S {T}/sock v echo hi").returncode != 0)
ok("the key on the memory has a passphrase", sh(f"cp {T}/usb/vault_admin_key/id_admin {T}/c; chmod 600 {T}/c; ssh-keygen -y -P '' -f {T}/c").returncode != 0)
r, s = run([B + "/vault_admin_open.sh", "v", T + "/usb", T + "/sock"], P); ok("opened again from the memory", r == 0 and sh(f"{T}/bin/ssh -S {T}/sock v echo hi").stdout == "hi\n", s); sh(f"{T}/bin/ssh -S {T}/sock -O exit v")
ok("nothing left in memory", not [x for x in os.listdir("/dev/shm") if x.startswith("tmp.")])
d.terminate(); print("all ok")
