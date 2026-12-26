---
id: KB-000011
tags:
  - WSL
  - binfmt
  - systemd
  - unattended-upgrades
  - JibunDev
related:
  - KB-000010
---

# ある WSL の環境で systemd が自動更新されると、全環境の Windows 連携（WSLInterop）が消える

## 症状

- 2026-12-10 06:40 ごろ、Ubuntu から `cmd.exe`・VS Code（`code`）・`wsl.exe` が
  `cannot execute binary file: Exec format error` で動かなくなった。
- Claude Code のプロンプト入力域にペーストできなくなった（推測: Windows 側のクリップボードを読めないため）。
- `ls /proc/sys/fs/binfmt_misc/` に `WSLInterop` が無く、`python3.12` だけがあった（06:09:57 に登録し直されていた）。

## 原因（確定）

- 06:08 に、同じ PC の別の環境 **JibunDev** で `apt-daily-upgrade`（unattended-upgrades）が走り、
  06:09:41–46 に **systemd 255.4-1ubuntu8.17 → .18** を更新した。
- その直後の 06:09:57 に binfmt の登録が全部やり直され、`/usr/lib/binfmt.d/` にある `python3.12` だけが戻った。
  `WSLInterop` は設定ファイルに無いので戻らなかった。
- WSL2 のカーネル 5.15 では `binfmt_misc` が**全環境で共有**。JibunDev で消えると Ubuntu からも消える
  （JibunDev 側の `/proc/sys/fs/binfmt_misc/` の時刻が Ubuntu 側と同じだったことで確認）。
- WSL の見張り役 `wsl-binfmt.service`（`/run/systemd/generator.early/`）は、`systemd-binfmt` の後に動いて WSLInterop を戻す。ただし、いつも続けて動くとは限らない（下の 06:09 と 07:21 の比較）。
- 07:21 に JibunDev で手で systemd .18 → .19 に更新して観測した（journal）:
  - 07:21:03 `systemd-binfmt.service` が走って登録を全部やり直した（起動時は WSL では飛ばされるが、更新中は走る）。
  - 07:21:04 WSL の見張り役 `wsl-binfmt.service` も続けて走り、`WSLInterop-late` を登録し直した。今回は 1 秒で自然に戻った。
  - 06:09 の自動更新のときの JibunDev の journal: 06:09:43 systemd が再実行（Reexecuting）、06:09:57 `systemd-binfmt.service` が止まって走り直した。`wsl-binfmt.service` の記録は無い（見張り役は動かなかった）。07:21 との違いの理由は未確認。
  - つまり「戻るときと戻らないときがある」。更新のあとで必ず確かめる必要がある。

## 対処 / 復旧手順

WSL を止めずに戻す（どの環境からでもよい）:

```bash
sudo sh -c 'echo :WSLInterop:M::MZ::/init:PF > /proc/sys/fs/binfmt_misc/register'
cd /mnt/c && cmd.exe /c ver   # 動けば復旧
```

確実だが全環境が止まる方法: Windows 側で `wsl --shutdown`。

## 検証方法

```bash
cat /proc/sys/fs/binfmt_misc/WSLInterop   # enabled / interpreter /init が出れば正常
```

## 備考

- JibunDev は利用者の PC に「もう一つの WSL の環境」として入る。**利用者の既存の Ubuntu の Windows 連携を壊しうる**ので、製品の不具合として扱う（docs/decisions.md 2026-12-10）。
- 利用者の Ubuntu 自身の自動更新でも同じことが起きうる。JibunDev だけの問題ではない。
- 対策の候補（未決定）: JibunDev で systemd 更新後に WSLInterop を登録し直す仕組みを入れる／自動更新を止める（安全面で不利）／カーネルが binfmt を環境ごとに分ける版の WSL を待つ。
