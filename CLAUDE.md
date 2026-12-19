# AdBlock（iPhone専用 広告ブロックアプリ）引き継ぎメモ

## 目的
280blocker と同等の標準ブロック能力を持つ iPhone 専用アプリを、サーバー費用ゼロで作る。
App Store 公開予定。PC版・Chrome拡張は作らない。

## 現状（2026-12-01 Mac で実機ビルド・インストール済み）
- Apple Developer Program **加入済み**（Team ID: NJSAZ6PY6D）。Network Extension / App Groups 利用可
- `project.yml` = **App Store 版**（Safari + App Group + ルール自動更新、フラグ `FULL`、DNSなし）
- `project-dns.yml` = 個人利用版（+AdGuard DNS 登録、`FULL DNS`）。**iPhone 14 には現在これが入っている**
- `project-vpn.yml` = ローカルVPN版（`FULL VPN DNS`）
- `project-free.yml` = 予備の無料ID用 Safari 単体版（App Group 無し、SNS切替・ホワイトリスト・DNS UI を非表示）
- Bundle ID: `com.hirokihasegawa.adblock`（拡張は `.ContentBlocker` / `.DNSTunnel`）

### 元の構成
- `App/` … SwiftUI 本体アプリ（Safari設定、DNSブロックON/OFF、ホワイトリスト、DNS許可リスト、ブロック数）
- `ContentBlocker/` … Safari コンテンツブロッカー拡張。App Group の設定を見て `Rules/ads.json` とホワイトリストを合成（SNSボタン非表示は 2026-12-02 に廃止）
- `DNSTunnel/` … NEPacketTunnelProvider によるローカルVPN。DNS(198.18.0.1宛て)だけをトンネルに通し、
  ブロック対象には NXDOMAIN、それ以外は 1.1.1.1 へ UDP 転送。リストはソート済みファイルを二分探索（メモリ50MB制限対策）
- `Shared/Shared.swift` … App Group の UserDefaults とルール合成
- `Rules/` … 生成済みルール（ads.json: AdGuard Base + Japanese 変換、dns_blocklist.txt: 約19.5万ドメイン）
- `tools/convert.py` … ABP形式 → Safari JSON / `tools/build_dns.py` … DNS用ドメイン一覧（バイト順ソート必須）
- `project.yml` … XcodeGen 定義（ターゲット: AdBlock / ContentBlocker / DNSTunnel）

## 次にやること
1. ~~ID置換・ビルド~~ 済み。ビルド: `xcodegen && xcodebuild -scheme AdBlock -destination 'id=<UDID>' -allowProvisioningUpdates -derivedDataPath build build`
2. ~~DNSブロックの実機動作確認~~ 済み（2026-12-01）。初回に原因不明のエラーが1度出たが再インストール後は正常。DNSManager はエラー時に domain/code も表示する
4. GitHub でルール自動更新: **稼働中（2026-12-02）**。公開リポジトリ https://github.com/HirokiHasegawa777/adblock-rules
   （git push は `gh` 認証、gh は /opt/homebrew/bin/gh）。Actions 手動実行で成功・ボットがコミット済み。
   bot が毎日 Rules/ をコミットするので、作業前に `git pull --rebase` すること
   - `tools/update_rules.py`: フィルター取得 → 変換 → `Rules/manifest.json`（version=UNIX時刻、sha256、件数）。中身が同じなら version 据え置き
   - `.github/workflows/update-rules.yml`: 毎日 03:00 JST に実行、manifest が変わったときだけコミット
   - アプリ: 起動・復帰時に6時間おきに確認 → sha256/ソート順を検証して App Group の `Rules/` に保存 →
     Safari 再読込＋トンネルに "reloadList"。拡張は `Shared.ruleURL` で取得版優先・無ければ同梱版。同梱版が新しければ取得版を破棄
   - 手元 Mac の python.org 版 Python は証明書エラーになるので `/usr/bin/python3` で実行する
3. ~~広告が効かない~~ 修正（2026-12-02）: ads.json に日本語入りスクリプトレット（`#%#`）が混入し、
   Safari のコンパイルが失敗してルール全体が無効だった。convert.py で除外。さらに AdGuard Base(safari/2) を追加し
   ads.json は約13.5万件/18MB（上限15万）。拡張はメモリ対策で JSON をパースせずバイト連結する。
   検証: WKContentRuleListStore で Mac 上コンパイル可能（scratchpad の compile.swift 相当を書けば再現できる）。
   アプリは読み込み失敗時に赤字でエラー表示する
5. ~~DNS方式の最終判断~~ **B に決定（2026-12-02）**: `project.yml` は NEDNSSettingsManager で AdGuard DNS（DoH）を登録
   （`App/DNSSettingsManager.swift`、entitlement `dns-settings`、DNSTunnel ターゲット無し）。DNS許可リストは
   onDemandRules の neverConnect で実現。ローカルVPN版は `project-vpn.yml`（フラグ `FULL VPN`）で残してある。
   → 2026-12-02 追記: AdGuard DNS の EULA（§1.2 書面同意のない利用禁止、§4 アクセスの販売禁止）上、アプリ組み込みは
   問い合わせが必要。ユーザー判断で「問い合わせが要るなら実装しない」→ **App Store 版は DNS なし（Safari のみ）**。
   DNS 版は project-dns.yml / project-vpn.yml で個人利用のみ

## App Store 公開準備（2026-12-02）
- プライバシーポリシー: `docs/privacy.html` → https://hirokihasegawa777.github.io/Adblock-rules/privacy.html （GitHub Pages、main /docs）
  App Store のプライバシーラベルは「データの収集なし」。問い合わせ先は GitHub Issues（メールは載せない）
- ライセンス: アプリの「このアプリについて → ライセンス」で AdGuard フィルター由来（GPLv3）を表記、全文 `Rules/LICENSE-GPLv3.txt` を同梱
- 名前: App Store 名「もぐもぐ広告ブロック」（2026-12-02 時点で日本の App Store に同名なし）、ホーム画面名「もぐもぐ」
- アイコン: ハムスターが「AD」をかじる。原本 `design/icon.svg` → `design/icon-1024.png`（不透明）→ `App/Assets.xcassets/AppIcon`
  PNG の再生成は WKWebView で SVG を描画する Swift スクリプトで行った（Mac に rsvg 等は無い）
- 掲載文: `design/appstore.md`、スクショ: `design/screenshots/`、サポート: docs/support.html
- 提出: `xcodegen --spec project.yml` → `xcodebuild -scheme AdBlock -configuration Release -destination 'generic/platform=iOS' -archivePath build/AdBlock.xcarchive -allowProvisioningUpdates archive`
  → `xcodebuild -exportArchive -archivePath build/AdBlock.xcarchive -exportOptionsPlist Config/ExportOptions.plist -allowProvisioningUpdates`（アップロードまで行う）
  提出前に CURRENT_PROJECT_VERSION を上げる。1.0 は承認済み（2026-12-19 時点）なので、以後の提出は MARKETING_VERSION も上げる（1.1 = ビルド 6 を 2026-12-20 に審査へ提出済み）。PrivacyInfo.xcprivacy（UserDefaults: CA92.1/1C8F.1）同梱

## 注意
- AdGuard フィルターは GPLv3。公開前にライセンス表記を確認
- 280blocker のルール・名称・見た目はコピーしない
- 既知の未対応: DNS over TCP、上流DNSの暗号化、YouTube広告
