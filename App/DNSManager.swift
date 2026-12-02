#if FULL && VPN
import Foundation
import NetworkExtension

/// DNSブロック（ローカルVPN）のオン・オフを管理する
@MainActor
final class DNSManager: ObservableObject {
    @Published private(set) var status: NEVPNStatus = .invalid
    @Published var errorMessage: String?
    private var manager: NETunnelProviderManager?
    private var observer: NSObjectProtocol?

    var isOn: Bool { [.connected, .connecting, .reasserting].contains(status) }

    var statusText: String {
        switch status {
        case .connected: return "有効"
        case .connecting: return "接続中…"
        case .reasserting: return "再接続中…"
        case .disconnecting: return "停止中…"
        default: return "オフ"
        }
    }

    init() {
        observer = NotificationCenter.default.addObserver(
            forName: .NEVPNStatusDidChange, object: nil, queue: .main
        ) { [weak self] note in
            guard let conn = note.object as? NEVPNConnection else { return }
            Task { @MainActor in self?.status = conn.status }
        }
        Task { await load() }
    }

    func load() async {
        let managers = try? await NETunnelProviderManager.loadAllFromPreferences()
        manager = managers?.first
        status = manager?.connection.status ?? .invalid
    }

    func setEnabled(_ on: Bool) async {
        do {
            let m = manager ?? NETunnelProviderManager()
            if on {
                let proto = NETunnelProviderProtocol()
                proto.providerBundleIdentifier = Shared.tunnelID
                proto.serverAddress = "端末内DNSフィルター"
                m.protocolConfiguration = proto
                m.localizedDescription = "AdBlock DNS"
                m.isEnabled = true
                // 再起動や回線切替のあとも自動で再接続する
                let rule = NEOnDemandRuleConnect()
                rule.interfaceTypeMatch = .any
                m.onDemandRules = [rule]
                m.isOnDemandEnabled = true
                try await m.saveToPreferences()   // 初回はここでVPN構成の追加許可が出る
                try await m.loadFromPreferences()
                try m.connection.startVPNTunnel()
            } else {
                m.isOnDemandEnabled = false
                try await m.saveToPreferences()
                m.connection.stopVPNTunnel()
            }
            manager = m
            errorMessage = nil
        } catch {
            let ns = error as NSError
            errorMessage = "\(ns.localizedDescription)\n(\(ns.domain) \(ns.code))"
            print("[DNSManager] setEnabled(\(on)) failed: \(ns)")
        }
    }

    /// 許可リストの変更をトンネルに伝える
    func reloadAllowlist() { send("reload") }

    /// ブロックリストを更新したことをトンネルに伝える
    func reloadList() { send("reloadList") }

    private func send(_ message: String) {
        guard status == .connected,
              let session = manager?.connection as? NETunnelProviderSession else { return }
        try? session.sendProviderMessage(Data(message.utf8)) { _ in }
    }
}
#endif
