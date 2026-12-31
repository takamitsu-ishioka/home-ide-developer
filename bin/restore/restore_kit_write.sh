#!/usr/bin/env bash
# Write what a new machine needs to put everything back (the makefile, its scripts, where the server is) next to the key on the USB memory.
# Then the folder can be copied to /root of a new Ubuntu:  cd; make build; make run
# <kit_dir> has to hold id_admin already (vault_admin_key_move.sh); the key is not touched. Run it again after bin/restore changed.
set -euo pipefail
NAME="$(basename "$0")"; DIR="$(cd "$(dirname "$0")" && pwd)"
usage() { { echo "$NAME: $1"; echo "usage: $NAME <kit_dir> <vault_conf>"; echo "example: $NAME /mnt/e/vault_admin_key ~/bin/backup/_vault.conf"; awk 'NR==1{next} /^#/{sub(/^# ?/, ""); print; next} {exit}' "$0"; } >&2; exit 1; }
[ "$#" -eq 2 ] || usage "Wrong number of arguments"
[ -f "$1/id_admin" ] || usage "No key there. Is the USB memory in? $1/id_admin"
grep -q '^host ' "$2" && grep -q '^hostkey ' "$2" || usage "Not a vault.conf: $2"
{ echo "Input:  $DIR, $2"; echo "Output: $1/ (makefile, packages.txt, restore_*.sh, vault.conf, README.txt)"; } >&2
cp "$DIR/makefile" "$DIR/packages.txt" "$DIR"/restore_*.sh "$1/"; cp "$2" "$1/vault.conf"
cat >"$1/README.txt" <<'R'
ひこばえ（JibunDevHikobae）: この PC が壊れたとき、新しい Ubuntu 24.04 で、今の環境を組み立て直す一式です。
1. このフォルダーの中身を全部、新しい Ubuntu の /root に写す
2. root で入る
3. apt-get update; apt-get install -y make
4. chmod +x /root/*.sh; cd; make build
   （鍵の合言葉と、鍵の包みの合言葉を、紙のノートを見て打つ）
5. 元の PC が動いていないことを確かめて、make run
R
sync; echo "$NAME: ok. Next: nothing to do" >&2
