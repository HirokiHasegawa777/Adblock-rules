#if FULL && !VPN
import Foundation
import NetworkExtension

/// DNSブロック（iOS の DNS 設定に AdGuard DNS を DoH で登録する方式）。
/// VPN を使わないので個人の Developer Program でも配布できる。
/// 登録後、ユーザーが 設定 → 一般 → VPNとデバイス管理 → DNS で本アプリを選ぶと有効になる。
@MainActor
final class DNSManager: ObservableObject {
    /// AdGuard DNS（広告・トラッカーをブロックする公開DNS）
    private static let dohURL = "https://dns.adguard-dns.com/dns-query"
    private static let servers = ["94.140.14.14", "94.140.15.15", "2a10:50c0::ad1:ff", "2a10:50c0::ad2:ff"]

    @Published private(set) var installed = false   // 構成を登録済みか
    @Published private(set) var enabled = false     // 設定アプリで選択されているか
    @Published var errorMessage: String?
    private var observer: NSObjectProtocol?

    private var manager: NEDNSSettingsManager { .shared() }

    var isOn: Bool { installed }
    var needsSelection: Bool { installed && !enabled }
    var statusText: String {
        if !installed { return "オフ" }
        return enabled ? "有効" : "未選択"
    }

    init() {
        observer = NotificationCenter.default.addObserver(
            forName: .NEDNSSettingsConfigurationDidChange, object: nil, queue: .main
        ) { [weak self] _ in
            Task { await self?.load() }
        }
        Task { await load() }
    }

    func load() async {
        do {
            try await manager.loadFromPreferences()
            installed = manager.dnsSettings != nil
            enabled = manager.isEnabled
        } catch {
            show(error)
        }
    }

    func setEnabled(_ on: Bool) async {
        do {
            try await manager.loadFromPreferences()
            if on {
                try await save()
            } else {
                try await manager.removeFromPreferences()
            }
            errorMessage = nil
        } catch {
            show(error)
        }
        await load()
    }

    /// 許可リストの変更を反映する（構成を保存し直す）
    func reloadAllowlist() {
        guard installed else { return }
        Task {
            do { try await save() } catch { show(error) }
        }
    }

    /// DNS のリストは AdGuard 側で更新されるので何もしない
    func reloadList() {}

    private func save() async throws {
        let dns = NEDNSOverHTTPSSettings(servers: Self.servers)
        dns.serverURL = URL(string: Self.dohURL)
        manager.dnsSettings = dns
        manager.localizedDescription = "AdBlock（AdGuard DNS）"
        // 許可リストのドメインは AdGuard DNS を通さず、回線の通常DNSで解決する
        var rules: [NEOnDemandRule] = []
        let allow = Shared.dnsAllowlist
        if !allow.isEmpty {
            let rule = NEOnDemandRuleEvaluateConnection()
            rule.connectionRules = [NEEvaluateConnectionRule(matchDomains: allow, andAction: .neverConnect)]
            rule.interfaceTypeMatch = .any
            rules.append(rule)
        }
        let connect = NEOnDemandRuleConnect()
        connect.interfaceTypeMatch = .any
        rules.append(connect)
        manager.onDemandRules = rules
        try await manager.saveToPreferences()
    }

    private func show(_ error: Error) {
        let ns = error as NSError
        errorMessage = "\(ns.localizedDescription)\n(\(ns.domain) \(ns.code))"
    }
}
#endif
