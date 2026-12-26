---
id: KB-000012
tags:
  - note
  - WXR
  - HTML
related: []
---

# note の WXR インポートは、引用（blockquote）の中の <br> を捨てて 1 段落につなぐ（仮説）

## 症状

複数行の引用が、公開した note 記事では改行なしでひとつながりになる（記事 383・382・368・351・350）。

## 原因（仮説）

note_import.xml の `<blockquote>…<br>…</blockquote>` は、取り込み後に `<blockquote><p>…(空白)…</p></blockquote>` になる。
記事 354・352・381 には改行が残った引用もあるが、XML の書き方は消えたものと同じ。354 には XML で空白だった所が `<br>` になった例があるので、残ったものは note の編集画面で手直ししたと推測（未確認）。
`<p>` の外側で `<blockquote>` を包む今の書き方は、引用の前後に空の段落も生むとみられる（未確認）。

## 対処 / 復旧手順

公開後は、note の編集画面で、引用の中の行の変わり目に Shift+Enter を入れる。

## 検証方法

公開記事の本文 `https://note.com/api/v3/notes/<key>` の data.body で、`<blockquote>` の中に `<br>` があるかを見る。

## 備考

改行が残る書き方（`<blockquote><p>…</p><p>…</p></blockquote>` など）は未検証。書き方を変えた試験用 WXR を下書きに取り込めば確かめられる。
