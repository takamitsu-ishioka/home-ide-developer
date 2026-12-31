#!/usr/bin/env bash
# Install what the environment needs from Ubuntu, and gh and cloudflared from the makers' own repositories. Run as root. Safe to run again.
# <packages_file>: one package a line. One that this Ubuntu does not have is told, and the others are installed.
set -euo pipefail
NAME="$(basename "$0")"
usage() { { echo "$NAME: $1"; echo "usage: $NAME <packages_file>"; echo "example: $NAME /root/packages.txt"; awk 'NR==1{next} /^#/{sub(/^# ?/, ""); print; next} {exit}' "$0"; } >&2; exit 1; }
[ "$#" -eq 1 ] && [ -f "$1" ] || usage "No packages file"
[ "$(id -u)" = 0 ] || usage "Run it as root"
export DEBIAN_FRONTEND=noninteractive NEEDRESTART_MODE=l
apt-get update -q; apt-get install -y -q --no-install-recommends ca-certificates curl
install -d -m 755 /etc/apt/keyrings
curl -fsSL https://cli.github.com/packages/githubcli-archive-keyring.gpg -o /etc/apt/keyrings/githubcli.gpg
curl -fsSL https://pkg.cloudflare.com/cloudflare-main.gpg -o /etc/apt/keyrings/cloudflare.gpg
echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/githubcli.gpg] https://cli.github.com/packages stable main" >/etc/apt/sources.list.d/github-cli.list
echo "deb [signed-by=/etc/apt/keyrings/cloudflare.gpg] https://pkg.cloudflare.com/cloudflared any main" >/etc/apt/sources.list.d/cloudflared.list
apt-get update -q
have=(); while IFS= read -r p; do [ -n "$p" ] || continue; if apt-cache show "$p" >/dev/null 2>&1; then have+=("$p"); else echo "$NAME: not in this Ubuntu: $p" >&2; fi; done <"$1"
apt-get install -y -q "${have[@]}" gh cloudflared
ln -sf /usr/share/zoneinfo/Asia/Tokyo /etc/localtime; echo Asia/Tokyo >/etc/timezone
echo "$NAME: ok" >&2
