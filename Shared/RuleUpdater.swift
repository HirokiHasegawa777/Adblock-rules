#if FULL
import Foundation
import CryptoKit

/// GitHub で毎日生成されるルールを取得して App Group 内に保存する。
/// サーバーは GitHub の raw 配信だけなので費用はかからない。
/// 送るのは固定URLへのGETだけで、閲覧履歴や設定は一切送らない。
enum RuleUpdater {
    /// manifest.json と各ルールファイルが置かれている場所（末尾の / は必須）
    static let baseURL = URL(string: "https://raw.githubusercontent.com/HirokiHasegawa777/adblock-rules/main/Rules/")!
    #if VPN
    static let files = ["ads.json", "dns_blocklist.txt"]
    #else
    static let files = ["ads.json"]   // DNS は AdGuard DNS 側のリストを使う
    #endif
    /// 自動確認の最短間隔
    static let interval: TimeInterval = 6 * 60 * 60

    struct Manifest: Decodable {
        struct File: Decodable { let sha256: String; let size: Int }
        let version: Int
        let files: [String: File]
    }

    enum UpdateError: LocalizedError {
        case badResponse(String), checksum(String), invalid(String)
        var errorDescription: String? {
            switch self {
            case .badResponse(let n): return "\(n) の取得に失敗しました"
            case .checksum(let n): return "\(n) のチェックサムが一致しません"
            case .invalid(let n): return "\(n) の内容が不正です"
            }
        }
    }

    /// 取得したルールの保存先（App Group 内）
    static var directory: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: Shared.appGroup)?
            .appendingPathComponent("Rules", isDirectory: true)
    }

    /// 現在使っているルールの版。取得版が無ければ同梱版
    static var currentVersion: Int {
        max(Shared.defaults.integer(forKey: "rulesVersion"), bundledVersion)
    }
    static var lastChecked: Date? {
        Shared.defaults.object(forKey: "rulesChecked") as? Date
    }

    private static var bundledVersion: Int {
        guard let url = Bundle.main.url(forResource: "manifest", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let m = try? JSONDecoder().decode(Manifest.self, from: data) else { return 0 }
        return m.version
    }

    /// アプリ更新で同梱版のほうが新しくなったら、古い取得版を消して同梱版に戻す
    static func discardIfOlderThanBundle() {
        let stored = Shared.defaults.integer(forKey: "rulesVersion")
        guard stored > 0, stored < bundledVersion, let dir = directory else { return }
        try? FileManager.default.removeItem(at: dir)
        Shared.defaults.removeObject(forKey: "rulesVersion")
    }

    /// 新しいルールがあれば取得する。更新したら true
    @discardableResult
    static func update(force: Bool = false) async throws -> Bool {
        discardIfOlderThanBundle()
        if !force, let last = lastChecked, Date().timeIntervalSince(last) < interval { return false }

        let manifest: Manifest = try JSONDecoder().decode(
            Manifest.self, from: try await fetch("manifest.json"))
        Shared.defaults.set(Date(), forKey: "rulesChecked")
        guard manifest.version > currentVersion else { return false }

        guard let dir = directory else { throw UpdateError.invalid("App Group") }
        let fm = FileManager.default
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)

        // すべて検証できてから差し替える（途中で失敗したら古いルールのまま）
        var staged: [(tmp: URL, dest: URL)] = []
        defer { staged.forEach { try? fm.removeItem(at: $0.tmp) } }
        for name in files {
            guard let info = manifest.files[name] else { throw UpdateError.invalid("manifest") }
            let data = try await fetch(name)
            let hash = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
            guard data.count == info.size, hash == info.sha256 else { throw UpdateError.checksum(name) }
            try validate(name, data)
            let tmp = dir.appendingPathComponent(name + ".download")
            try data.write(to: tmp, options: .atomic)
            staged.append((tmp, dir.appendingPathComponent(name)))
        }
        for s in staged {
            if fm.fileExists(atPath: s.dest.path) {
                _ = try fm.replaceItemAt(s.dest, withItemAt: s.tmp)
            } else {
                try fm.moveItem(at: s.tmp, to: s.dest)
            }
        }
        Shared.defaults.set(manifest.version, forKey: "rulesVersion")
        return true
    }

    private static func fetch(_ name: String) async throws -> Data {
        var req = URLRequest(url: baseURL.appendingPathComponent(name))
        req.cachePolicy = .reloadIgnoringLocalCacheData
        req.timeoutInterval = 60
        let (data, resp) = try await URLSession.shared.data(for: req)
        guard (resp as? HTTPURLResponse)?.statusCode == 200 else { throw UpdateError.badResponse(name) }
        return data
    }

    /// 拡張が読めない形式を保存しないための最低限の確認
    private static func validate(_ name: String, _ data: Data) throws {
        switch name {
        case "ads.json":
            guard let arr = try? JSONSerialization.jsonObject(with: data) as? [Any], !arr.isEmpty
            else { throw UpdateError.invalid(name) }
        case "dns_blocklist.txt":
            // 二分探索するのでバイト順ソートが崩れていたら使わない
            let lines = data.split(separator: 0x0A)
            guard lines.count > 1000,
                  zip(lines, lines.dropFirst()).allSatisfy({ $0.lexicographicallyPrecedes($1) })
            else { throw UpdateError.invalid(name) }
        default: break
        }
    }
}
#endif
