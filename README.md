# AdBlock（iPhone専用）

- **Safari広告ブロック**: コンテンツブロッカー拡張（`ContentBlocker/`）
- **DNSブロック**: iOS の DNS 設定に AdGuard DNS（DoH）を登録（`App/DNSSettingsManager.swift`）。
  ローカルVPN版（`project-vpn.yml`）は端末内で判定する（`DNSTunnel/`）。DNS（198.18.0.1宛て）だけをトンネルに通し、
  広告ドメインには NXDOMAIN を返します。それ以外は上流DNS（1.1.1.1）へ転送します。通常の通信はトンネルを通りません。

## ビルド（Mac）
- 通常（App Store 版）: `xcodegen` → Safari 広告ブロック + 設定共有 + ルール自動更新
- DNSブロック付き（個人利用）: `xcodegen --spec project-dns.yml`（AdGuard DNS）/ `project-vpn.yml`（ローカルVPN）
- 無料Apple ID: `xcodegen --spec project-free.yml` → Safari 単体版（DNSブロック・設定共有なし）

1. `brew install xcodegen`
2. `project.yml` の DEVELOPMENT_TEAM と `com.example.*`（bundle ID / App Group）を自分のものに変更。
   `Shared/Shared.swift` の appGroup / extensionID / tunnelID も同じ値にする
3. `xcodegen` → `AdBlock.xcodeproj` を開く
4. Signing & Capabilities で App Groups と Network Extensions（Packet Tunnel）が3ターゲットに付いているか確認
5. 実機を選んで実行（Network Extension はシミュレータでは動きません）

## iPhone側
- Safari: 設定 → アプリ → Safari → 拡張機能 → AdBlock をオン
- DNS: アプリで「DNSブロック」をオン → 設定 → 一般 → VPNとデバイス管理 → DNS で「AdBlock」を選択

## ルール更新
GitHub Actions が毎日 `tools/update_rules.py` を実行し、変更があれば `Rules/` をコミットします。
アプリは `Rules/manifest.json` を見て新しい版だけを取得します。手動で作り直す場合は `python3 tools/update_rules.py`。

個別に変換する場合:
```
python3 tools/convert.py <ABP形式> Rules/ads.json
python3 tools/build_dns.py Rules/dns_blocklist.txt filters/adguard_dns.txt filters/adguard_mobile.txt filters/adguard_japanese.txt filters/ads.txt
```
`dns_blocklist.txt` はバイト順ソートが必須です（アプリ側で二分探索するため）。

## ライセンス（ルール）
`Rules/ads.json` と `Rules/dns_blocklist.txt` は AdGuard のフィルター
（[AdGuardFilters](https://github.com/AdguardTeam/AdGuardFilters)、[AdGuardSDNSFilter](https://github.com/AdguardTeam/AdGuardSDNSFilter)）
を変換したもので、GPLv3 に従います。
