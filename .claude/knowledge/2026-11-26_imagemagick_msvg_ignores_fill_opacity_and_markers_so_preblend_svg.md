---
id: KB-000005
tags:
  - ImageMagick
  - SVG
  - ChatGPT
  - note-article-manager
related:
  - KB-000004
---

# ImageMagick内蔵SVG描画(MSVG)は fill-opacity・marker・複数font-familyを無視する → SVG側で事前に吸収する

## 症状

`convert -background white x.svg x.png` で、
- 半透明(`fill-opacity=".1"` 等)のはずの箱が不透明の濃い色で塗りつぶされる
- `marker-end` の矢じりが描かれない
- `font-family="Noto Sans CJK JP, sans-serif"` だと日本語が全く描画されない(空白になる)

## 原因（確定）

このWSL環境のImageMagickにはrsvg/inkscapeデリゲートが無く、内蔵の MSVG レンダラーが使われる。
MSVG は opacity系属性と marker を実装しておらず、font-family のカンマ区切りリストも解決できない。

## 対処 / 復旧手順

- 半透明: 白背景と事前合成した不透明色に置換する(`c*a + 255*(1-a)`)。
- 矢じり: marker をやめ、三角形の `<path ... z" fill=...>` で描く。
- フォント: `font-family="Noto Sans CJK JP"` と単一ファミリーで指定する(`fc-list :lang=ja family` で確認)。

実装例: note-article-manager の `tools/chatgpt_share_convert.py` の `normalize_svg()`。

## 検証方法

```bash
convert -list format | grep -i svg   # "MSVG ... ImageMagick's own SVG internal renderer" なら該当
```

生成PNGを目視確認する。

## 備考

ChatGPT共有ページ(https://chatgpt.com/share/<id>)は会話データを React Router の turbo-stream 形式
(`streamController.enqueue("...")`)で埋め込んでいる。回答中の図は Svelte風テンプレート
(`{#each}`/`{#if}`/`{式}`)+JSX風属性名(fontSize等)のSVGで、`currentColor` を使う。
テンプレート式は外部入力なので Node 等で実行せず、限定的な式評価器で評価すること。
