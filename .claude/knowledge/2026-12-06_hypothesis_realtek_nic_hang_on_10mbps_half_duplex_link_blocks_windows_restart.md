---
id: KB-000008
tags:
  - Windows
  - network
  - Realtek
  - hardware
  - WSL
related: []
---

# Realtek の LAN チップが 10 Mbps・半二重のリンクで固まり、Windows の再起動が終わらなくなる（仮説）

## 症状

- この PC だけが LAN を見失う（2026-10 以降、ときどき）
- 再起動すると、くるくるが永遠に回る。リセットボタンならすぐ起動する
- システムログに NDIS 10400 が約 30 秒おきに並ぶ:
  「The network driver detected that its hardware has stopped responding to commands.」
- 10400 が急に増えた日と、強制リセット（Kernel-Power 41・6008）の日が一致: 10/9（254 回）、10/24〜25、11/20〜21、12/6（269 回）。平常の日は 2 回前後
- リンクが 10 Mbps・半二重（実測の速さ約 1.07 MB/s）。ケーブルの両端の差し直しでも、ルーターの別の口でも変わらず
- `Get-NetAdapterPowerManagement` が「A device attached to the system is not functioning」

## 原因（仮説）

- チップが応答しなくなり、ドライバーがリセットを繰り返す → 終了処理がチップを止められず待ち続ける → 電源を切ればチップが初期化されるので直る
- 引き金の候補: 古いケーブル（線の傷みで速度の自動調整に失敗し 10/半二重へ）、古いルーターと省電力の機能（EEE・グリーンイーサネット・Gigabit Lite・Power Saving Mode がすべて有効）の相性、古いドライバー（10.42、2020-05）、チップの劣化
- 機器: Realtek PCIe GbE Family Controller、Windows 11 Pro 10.0.26300。ルーターとケーブルは非常に古い

## 対処 / 復旧手順

```bash
# WSL から（読み取りだけ）。リンクの速さ
cd /mnt/c; powershell.exe -NoProfile -Command "Get-NetAdapter | ? InterfaceDescription -like 'Realtek*' | select Status,LinkSpeed,FullDuplex"
# 日ごとのチップのリセットの回数と強制リセット
cd /mnt/c; powershell.exe -NoProfile -Command "Get-WinEvent -FilterHashtable @{LogName='System';StartTime=(Get-Date).AddDays(-60);Id=10400,41,6008} | group {\$_.TimeCreated.ToString('yyyy-MM-dd')},Id | sort Name | % { \$_.Name + ' : ' + \$_.Count }"
```

切り分けの順（安い順）: ケーブルを替える（2026-12-06 に CAT6A を購入、到着待ち）→ 電源を完全に抜いて入れ直す → 省電力の機能を無効 → ドライバー更新 → USB/PCIe の LAN アダプターを足す。

## 検証方法

- 替えた後にリンクが 1 Gbps（ルーターが古ければ 100 Mbps）・全二重になり、10400 が平常の 2 回前後/日に戻る
- 何で直ったかが分かったら、ファイル名を verified_/refuted_ に変える

## 備考

- 差し直しのときに、リンク断の記録がログに残らなかった。Hyper-V-VmSwitch 291 は出た
- 2026-12-06 17:38 シャットダウン → 電源ケーブルを抜いて 30 秒 → 17:52 起動。それでも 10 Mbps・半二重（実測約 1.03 MB/s）。チップの電源を落としても変わらないので、ケーブルとチップの物理層が残る
- この PC は高速スタートアップが有効（HiberbootEnabled=1）。シャットダウンは休止状態で、LastBootUpTime は 17:14:44 のまま変わらない。ドライバーは読み込み直されていない
- 2026-12-08 ケーブルを CAT6A（BSLS6ANU20BK）に交換。**10 Mbps・半二重 → 100 Mbps・全二重**、実測 約 1.03 → 11.0 MB/s、ping 10 回で損失なし（交換前 15:52、交換後 16:14 に測定）
  - 訂正（同日、ユーザーの話）: 交換前は ルーター⇔ハブ⇔PC だった。交換でハブも外れたなら、ケーブルとハブの 2 つが同時に変わっており、**原因は未確定**。10 Mbps・半二重は古い 10BASE-T のリピーターハブの動作そのものなので、ハブが最有力。切り分けは、古いケーブルでルーターと PC を直結し、100 Mbps・全二重になるか（なればハブが原因）
  - 未確定: チップが固まる（10400 の連発）・再起動が終わらない件も、これで直るか。数週間の観測が要る（平常でも 1 日 2 回前後は出る）
  - 1 Gbps にならないのは、ルーターの口が 100 Mbps のためと思われる（未確認）
