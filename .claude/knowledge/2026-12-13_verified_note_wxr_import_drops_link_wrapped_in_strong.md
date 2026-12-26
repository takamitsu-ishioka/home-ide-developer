---
id: KB-000015
tags:
  - note
  - WXR
  - HTML
  - link
related:
  - KB-000012
---

# note の WXR インポートは、<strong> に包まれたリンク（<a>）を落とす

## 症状

2026-12-13、記事 388 を note_import.xml で取り込んだら、
`<strong><a href="…">演繹一辺倒からの脱却</a></strong>` のリンクが消えていた。
山田が公開後に note の編集画面で手直しした。

## 原因

山田の観察（2026-12-13、本人「原因はわかっています」）：`<strong>` があると、note のインポーターがリンクを落とす。
`<a>` の内側に `<strong>` を置く形（`<a><strong>…</strong></a>`）でも落ちるかは未確認。

## 対処 / 復旧手順

- article.html では、リンクを `<strong>` で包まない。記事 388 では `<strong>` を外した。
- 公開後に気づいたら、note の編集画面でリンクを付け直す。
- 2026-12-13 から、export_note_import.py が `--html-source` で WXR を作る前に、`<strong>`（`<b>`）と `<a>` の入れ子を見つけて止める（逆の入れ子も止める）。

```bash
grep -nE '<strong>[^<]*<a |</a>[^<]*</strong>' 'articles/<記事ディレクトリ>/article.html'
```
