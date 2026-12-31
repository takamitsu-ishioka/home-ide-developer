#!/usr/bin/env bash
# Prepare the backup server. Runs there as root; called only by vault_server_setup.sh. Safe to run again.
# Reads vault_gate.sh, vault_snapshot.sh and pc.pub from its own directory.
set -euo pipefail
[ "$(id -u)" = 0 ] && [ "$#" -eq 0 ] || { echo "$(basename "$0"): run through vault_server_setup.sh" >&2; exit 1; }
D="$(cd "$(dirname "$0")" && pwd)"; V=/home/vault; L=/usr/local/lib/vault
command -v rrsync >/dev/null || { echo "rrsync is missing" >&2; exit 1; }
ssh-keygen -lf "$D/pc.pub" >/dev/null
echo "1/6 time zone, and 1GB of swap for git" >&2
timedatectl set-timezone Asia/Tokyo
if [ ! -e /swapfile ]; then fallocate -l 1G /swapfile; chmod 600 /swapfile; mkswap -q /swapfile; fi
grep -q '^/swapfile ' /etc/fstab || echo '/swapfile none swap sw 0 0' >>/etc/fstab
swapon --show=NAME --noheadings | grep -qx /swapfile || swapon /swapfile
echo "2/6 the user vault, without a password; its home belongs to root" >&2
id vault >/dev/null 2>&1 || useradd --create-home --shell /bin/bash vault
passwd -l vault >/dev/null
chown root:vault $V; chmod 750 $V
install -d -o vault -g vault -m 700 $V/files $V/git
echo "3/6 the programs" >&2
install -d -m 755 $L; install -m 755 "$D/vault_gate.sh" "$D/vault_snapshot.sh" $L/
echo "4/6 the git repository and the key of the PC" >&2
if [ ! -d $V/git/private.git ]; then runuser -u vault -- env HOME=/nonexistent git init -q --bare -b main $V/git/private.git; fi
install -d -o root -g vault -m 750 $V/.ssh
printf 'restrict,command="%s/vault_gate.sh %s" %s\n' $L $V "$(cat "$D/pc.pub")" >$V/.ssh/authorized_keys
chown root:vault $V/.ssh/authorized_keys; chmod 640 $V/.ssh/authorized_keys
echo "5/6 the daily copies, 04:30" >&2
install -d -m 700 /var/vault
cat >/etc/systemd/system/vault-snapshot.service <<U
[Unit]
Description=Copy the vault to where the key of the PC cannot reach
[Service]
Type=oneshot
ExecStart=$L/vault_snapshot.sh $V /var/vault 5
Nice=10
U
cat >/etc/systemd/system/vault-snapshot.timer <<U
[Unit]
Description=Daily copy of the vault
[Timer]
OnCalendar=*-*-* 04:30
Persistent=true
[Install]
WantedBy=timers.target
U
systemctl daemon-reload; systemctl enable -q --now vault-snapshot.timer
echo "6/6 ssh: keys only, no root, only these two users" >&2
cat >/etc/ssh/sshd_config.d/10-vault.conf <<U
PasswordAuthentication no
KbdInteractiveAuthentication no
PermitRootLogin no
AllowUsers ubuntu vault
X11Forwarding no
U
sshd -t || { rm /etc/ssh/sshd_config.d/10-vault.conf; echo "sshd refused the settings; taken back" >&2; exit 1; }
systemctl reload-or-restart ssh
echo "done" >&2
