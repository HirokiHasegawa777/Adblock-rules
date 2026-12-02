# App Store スクリーンショット（6.9インチ: 1320×2868）

| ファイル | 内容 |
|---|---|
| 01.png | 広告を、もぐもぐ。（使う前と後の比較） |
| 02.png | スイッチひとつでかんたん設定（アプリ画面） |
| 03.png | 毎日、自動でパワーアップ（ルール・自動更新） |
| 04.png | 見たページは集めません（プライバシー・ホワイトリスト） |

## 作り直し方
1. シミュレーター（iPhone 18 Pro Max）でアプリ画面を撮る:
   `xcrun simctl launch <SIM> com.hirokihasegawa.adblock -screenshot -AppleLanguages '(ja)' -AppleLocale ja_JP -whitelist '(news.example.jp, shop.example.com)'`
   → `xcrun simctl io <SIM> screenshot src/app-top.png`
   （`-screenshot` はシミュレーター限定で「Safariで有効です」表示にする撮影用フラグ）
2. `src/` に `app-top.png` と `icon.png`（`design/icon-1024.png`）を置き、
   `swift design/render.swift src/shot1.html 01.png 1320 2868` のように描画する
