import Foundation

enum Shared {
    static let appGroup = "group.com.hirokihasegawa.adblock"
    static let extensionID = "com.hirokihasegawa.adblock.ContentBlocker"
    static let tunnelID = "com.hirokihasegawa.adblock.DNSTunnel"

    #if FULL
    /// アプリと拡張で共有する設定（App Group 必須 = 有料アカウント）
    static let hasSharedSettings = true
    static var defaults: UserDefaults { UserDefaults(suiteName: appGroup) ?? .standard }
    #else
    /// 無料アカウント版は App Group が無く、拡張からアプリの設定が見えない。
    /// 拡張側は常に既定値（広告ブロックON・SNS非表示OFF・ホワイトリスト無し）で動く。
    static let hasSharedSettings = false
    static var defaults: UserDefaults { .standard }
    #endif

    static var adsEnabled: Bool {
        get { defaults.object(forKey: "ads") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "ads") }
    }
    static var snsHidden: Bool {
        get { defaults.object(forKey: "sns") as? Bool ?? false }
        set { defaults.set(newValue, forKey: "sns") }
    }
    static var whitelist: [String] {
        get { defaults.stringArray(forKey: "whitelist") ?? [] }
        set { defaults.set(newValue, forKey: "whitelist") }
    }

    /// DNSブロックで許可するドメイン（サブドメインも含む）
    static var dnsAllowlist: [String] {
        get { defaults.stringArray(forKey: "dnsAllowlist") ?? [] }
        set { defaults.set(newValue, forKey: "dnsAllowlist") }
    }
    /// DNSでブロックした累計件数
    static var blockedCount: Int {
        get { defaults.integer(forKey: "blockedCount") }
        set { defaults.set(newValue, forKey: "blockedCount") }
    }

    /// ルールファイルの場所。アプリが取得した最新版（App Group 内）があればそれを、無ければ同梱版を使う
    static func ruleURL(_ name: String, _ ext: String, bundle: Bundle) -> URL? {
        #if FULL
        if let dir = RuleUpdater.directory {
            let url = dir.appendingPathComponent("\(name).\(ext)")
            if FileManager.default.fileExists(atPath: url.path) { return url }
        }
        #endif
        return bundle.url(forResource: name, withExtension: ext)
    }

    /// 設定に応じてルールを合成する（アプリと拡張の両方から呼べる）。
    /// ads.json は十数MBあり、JSON として読み込むと拡張のメモリ上限を超えるため、
    /// 各ファイルの外側の [ ] を外してバイト列のままつなぐ。
    static func buildRules(bundle: Bundle) -> Data {
        var parts: [Data] = []
        func load(_ name: String) {
            guard let url = ruleURL(name, "json", bundle: bundle),
                  let data = try? Data(contentsOf: url, options: .mappedIfSafe),
                  let body = arrayBody(data) else { return }
            parts.append(body)
        }
        if adsEnabled { load("ads") }
        if snsHidden { load("sns") }
        // ホワイトリストは必ず最後（ignore-previous-rules）
        let domains = whitelist.map { "*" + $0.lowercased() }
        if !domains.isEmpty && !parts.isEmpty {
            let rule: [String: Any] = [
                "trigger": ["url-filter": ".*", "if-domain": domains],
                "action": ["type": "ignore-previous-rules"]
            ]
            if let d = try? JSONSerialization.data(withJSONObject: rule) { parts.append(d) }
        }
        // 空だとエラーになるため、無害なダミーを入れる
        if parts.isEmpty {
            parts = [Data(#"{"trigger":{"url-filter":"^https://invalid\\.invalid/"},"action":{"type":"block"}}"#.utf8)]
        }
        var out = Data("[".utf8)
        for (i, p) in parts.enumerated() {
            if i > 0 { out.append(UInt8(ascii: ",")) }
            out.append(p)
        }
        out.append(UInt8(ascii: "]"))
        return out
    }

    /// JSON 配列 "[ ... ]" の中身だけを返す（空配列なら nil）
    private static func arrayBody(_ data: Data) -> Data? {
        let isSpace: (UInt8) -> Bool = { $0 == 0x20 || $0 == 0x0A || $0 == 0x0D || $0 == 0x09 }
        guard let first = data.firstIndex(where: { !isSpace($0) }),
              let last = data.lastIndex(where: { !isSpace($0) }),
              data[first] == UInt8(ascii: "["), data[last] == UInt8(ascii: "]"), first < last
        else { return nil }
        let body = data[(first + 1)..<last]
        guard body.contains(where: { !isSpace($0) }) else { return nil }
        return Data(body)
    }
}
