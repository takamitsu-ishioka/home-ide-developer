#!/usr/bin/env bash
# Try the vault on this PC: a stand-in for ssh starts the real vault_gate.sh. No server, no network. Takes no arguments.
set -euo pipefail
B="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
is() { if [ "$2" = "$3" ]; then echo "ok   $1"; else echo "NG   $1: [$2], expected [$3]"; exit 1; fi; }
no() { local w="$1"; shift; if "$@" >"$T/out" 2>&1; then echo "NG   $w: was allowed"; exit 1; else echo "ok   refused: $w"; fi; }
V="$T/vault"; mkdir -p "$T/bin" "$V/files" "$V/git" "$T/copies" "$T/home/note" "$T/home/log" "$T/home/repo"
git init -q --bare -b main "$V/git/private.git"
cat >"$T/bin/ssh" <<S
#!/usr/bin/env bash
while [[ "\$1" == -* ]]; do [ "\$1" = -o ] && shift; shift; done; shift
SSH_ORIGINAL_COMMAND="\$*" exec "$B/vault_gate.sh" "$V"
S
chmod +x "$T/bin/ssh"; export PATH="$T/bin:$PATH" HOME="$T/home"
git config --global user.name t; git config --global user.email t@example.com; git config --global init.defaultBranch main
cd "$HOME"; echo a >note/a.txt; echo secret >note/.env; echo secret >note/.env.PROD; echo t >note/.env.template; echo k >note/x.pem; echo k >note/token.json; echo '_*' >.gitignore; echo p >note/_private
echo 1 >log/l.jsonl; echo secret >log/.env; echo k >log/token.json; echo t >log/.env.PROD.template; git init -q repo; echo r >repo/r; mkdir repo/big; echo b >repo/big/b
printf 'git\tnote\nfiles\tlog\nfiles\trepo\nskip\trepo/big\n' >"$T/targets"
send() { "$B/vault_send.sh" v "$T/targets" "$HOME/.v/private.git" "$@" 2>"$T/err"; }
vg() { git --git-dir="$V/git/private.git" "$@"; }
is "dry run: writes nothing" "$(send --dry-run | grep -c .) $(ls -A "$V/files" | wc -l) $([ -e .v/private.git ] && echo made || echo none)" "$(send --dry-run | grep -c .) 0 none"
send; is "git: what is private is there, keys are not" "$(vg ls-tree -r --name-only main | xargs)" "note/.env.template note/_private note/a.txt"
is "files: there, with the repository; keys are not" "$(cd "$V/files"; ls -A log | xargs) $(cat repo/r) $([ -d repo/.git ] && echo git)" ".env.PROD.template l.jsonl r git"
is "what is skipped is not there" "$([ -e "$V/files/repo/big" ] && echo there || echo none)" none
c1="$(vg rev-parse main)"; send; is "nothing changed: no new commit" "$(vg rev-parse main)" "$c1"
"$B/vault_snapshot.sh" "$V" "$T/copies" 0 2>/dev/null; first="$(ls "$T/copies")"
echo b >note/a.txt; rm note/_private; echo 2 >>log/l.jsonl; sleep 1; send
is "git: the change is sent, the old one is kept" "$(vg show main:note/a.txt) $(vg show main~1:note/a.txt) $(vg show main~1:note/_private)" "b a p"
is "files: the grown log is sent" "$(xargs <"$V/files/log/l.jsonl")" "1 2"
is "the copy of before still has the old log" "$(cat "$T/copies/$first/files/log/l.jsonl")" 1
rm -r log; send && r=0 || r=$?; is "a target went away here: told, and kept there" "$r $(ls "$V/files/log/l.jsonl" | wc -l)" "1 1"
sleep 1; "$B/vault_snapshot.sh" "$V" "$T/copies" 0 2>/dev/null; is "two copies; what did not change is stored once" "$(ls "$T/copies" | wc -l) $(stat -c %h "$T/copies/$first/files/repo/r")" "2 2"
is "status" "$(ssh v status | head -1 | grep -c '2 copies kept')" 1
no "too little room: no copy" "$B/vault_snapshot.sh" "$V" "$T/copies" 999999; is "and it is said" "$(ssh v status | grep -c STOPPED)" 1
no "reading by git" git clone -q v:private.git "$T/c"
no "reading by rsync" rsync -a v:log/ "$T/r/"
no "deleting by rsync" rsync -a --delete note/ v:repo/
no "a shell" ssh v; no "a command" ssh v cat /etc/passwd
no "a command behind status" ssh v 'status; id'; no "a command behind git" ssh v "git-receive-pack 'private.git'; id"; no "another repository" ssh v "git-receive-pack '../../x.git'"
P=(git --git-dir="$HOME/.v/private.git"); no "rewriting the history" "${P[@]}" push -q --force v:private.git main~1:refs/heads/main
no "deleting the branch" "${P[@]}" push -q v:private.git :refs/heads/main
mkdir -p "$T/evil" "$T/evil2/out"; ln -s "$V/git" "$T/evil/out"; rsync -a "$T/evil/" v:./ 2>/dev/null; echo x >"$T/evil2/out/planted"; rsync -a "$T/evil2/" v:./ >/dev/null 2>&1 || true
is "a link does not lead out of files/" "$([ -e "$V/git/planted" ] && echo out || echo in)" in
rsync -a "$T/evil2/out/planted" v:../git/ >/dev/null 2>&1 || true; is "nor does .." "$([ -e "$V/git/planted" ] && echo out || echo in)" in
mkdir -p .ssh .aws new/deep; echo k >.ssh/my; echo k >.aws/credentials; echo h >.hist; echo n >new/deep/n; echo c >note/cache; echo e >new/.env.example
printf '# keys\n.ssh\n.aws\n.hist\n-other\n' >"$T/home/list"; printf 'git\tnote\nfiles\t.\nskip\tnote/cache\n' >"$T/targets"; no "the whole home without a keys line" send
printf 'keys\tnolist\n' >>"$T/targets"; no "the whole home with a list that is not there" send
sed -i 's/nolist/list/' "$T/targets"; send; F="$V/files"; is "the whole home: a new folder nobody wrote down is there" "$(cat "$F/new/deep/n" "$F/new/.env.example" | xargs)" "n e"
is "the whole home: no key in plain, no skipped one" "$(cd "$F"; ls -d .ssh .aws .hist note/cache note/.env note/x.pem note/token.json 2>/dev/null | wc -l)" 0
printf 'git\trepo\n' >"$T/targets"; no "a repository as a git target" send; printf 'git\t../x\n' >"$T/targets"; no "a path outside home" send
echo "all ok"
