# App Store スクリーンショット（6.9インチ: 1320×2868）

| ファイル | 内容 | 元 |
|---|---|---|
| 01.png | スイッチひとつでかんたん設定（アプリ画面全体） | src/shot-top.html |
| 02.png | 好きなサイトは広告を表示（ホワイトリストを拡大） | src/shot-whitelist.html |
| 03.png | ルールは毎日自動で更新（ブロックルールを拡大） | src/shot-rules.html |

6.3inch/ は同じ画像を 1206×2622 に縮小したもの（`sips -z 2622 1206`）。

**注意（2026-12-11 審査で却下）**: スクショの大半は実際のアプリ画面でなければならない（ガイドライン 2.3.3）。
イラストや機能説明だけの画像は使わない。見出しや説明文に「Safari」を入れない（5.2.5）。

## 作り直し方
1. シミュレーター（iPhone 18 Pro Max）でアプリ画面を撮る:
   `xcrun simctl launch <SIM> com.hirokihasegawa.adblock -screenshot -AppleLanguages '(ja)' -AppleLocale ja_JP -whitelist '(news.example.jp, shop.example.com)'`
   → `xcrun simctl io <SIM> screenshot src/app-top.png`
   （`-screenshot` はシミュレーター限定で「Safariで有効です」表示にする撮影用フラグ）
2. `src/app-top.png` に置き、`swift design/render.swift src/shot-top.html 01.png 1320 2868` のように描画する
