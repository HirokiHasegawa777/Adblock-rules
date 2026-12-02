import NetworkExtension
import Network

/// DNS だけをトンネルに通し、端末内で広告ドメインを判定するローカルVPN。
/// 通常の通信はトンネルを通らない（DNSサーバー 198.18.0.1 宛てだけを経路に入れる）。
final class PacketTunnelProvider: NEPacketTunnelProvider {
    private static let fakeDNS = "198.18.0.1"
    private static let upstreamHost = "1.1.1.1"   // 上流DNS（変更可）

    private struct Pending { let query: DNSQuery; let date: Date }

    private let queue = DispatchQueue(label: "adblock.dns")
    private var filter = DomainFilter()
    private var upstream: NWConnection?
    private var pending: [UInt16: Pending] = [:]
    private var nextID: UInt16 = 0
    private var unflushedBlocks = 0

    override func startTunnel(options: [String: NSObject]?, completionHandler: @escaping (Error?) -> Void) {
        filter.load()

        let settings = NEPacketTunnelNetworkSettings(tunnelRemoteAddress: "127.0.0.1")
        let ipv4 = NEIPv4Settings(addresses: ["198.18.0.2"], subnetMasks: ["255.255.255.255"])
        ipv4.includedRoutes = [NEIPv4Route(destinationAddress: Self.fakeDNS, subnetMask: "255.255.255.255")]
        settings.ipv4Settings = ipv4
        let dns = NEDNSSettings(servers: [Self.fakeDNS])
        dns.matchDomains = [""]          // すべてのドメインの名前解決をこのDNSへ
        settings.dnsSettings = dns
        settings.mtu = 1500

        setTunnelNetworkSettings(settings) { [weak self] error in
            guard let self else { return }
            if let error { completionHandler(error); return }
            self.queue.async {
                self.connectUpstream()
                self.readPackets()
            }
            completionHandler(nil)
        }
    }

    override func stopTunnel(with reason: NEProviderStopReason, completionHandler: @escaping () -> Void) {
        queue.sync {
            upstream?.cancel()
            flushCount()
        }
        completionHandler()
    }

    /// アプリから "reload" を受けたら許可リストを、"reloadList" を受けたらブロックリストごと読み直す
    override func handleAppMessage(_ messageData: Data, completionHandler: ((Data?) -> Void)?) {
        if messageData == Data("reload".utf8) {
            queue.async { self.filter.reloadAllowlist() }
        } else if messageData == Data("reloadList".utf8) {
            // 読み込みは別スレッドで行い、その間は古いリストで判定を続ける
            DispatchQueue.global(qos: .utility).async {
                var f = DomainFilter()
                f.load()
                self.queue.async { self.filter = f }
            }
        }
        completionHandler?(nil)
    }

    // MARK: - パケット処理

    private func readPackets() {
        packetFlow.readPackets { [weak self] packets, _ in
            guard let self else { return }
            self.queue.async { packets.forEach(self.handle) }
            self.readPackets()
        }
    }

    private func handle(_ packet: Data) {
        guard let q = DNSQuery.parse(packet) else { return }
        if filter.isBlocked(q.name) {
            packetFlow.writePackets([q.blockedResponse()], withProtocols: [AF_INET as NSNumber])
            unflushedBlocks += 1
            if unflushedBlocks >= 20 { flushCount() }
        } else {
            forward(q)
        }
    }

    private func forward(_ q: DNSQuery) {
        if pending.count > 1000 {   // 応答の来なかった古い問い合わせを掃除
            let limit = Date().addingTimeInterval(-10)
            pending = pending.filter { $0.value.date > limit }
        }
        repeat { nextID &+= 1 } while pending[nextID] != nil
        pending[nextID] = Pending(query: q, date: Date())

        var payload = q.dns
        payload[0] = UInt8(nextID >> 8); payload[1] = UInt8(nextID & 0xff)
        upstream?.send(content: Data(payload), completion: .contentProcessed { _ in })
    }

    private func connectUpstream() {
        upstream?.cancel()
        let c = NWConnection(host: NWEndpoint.Host(Self.upstreamHost), port: 53, using: .udp)
        c.stateUpdateHandler = { [weak self] state in
            if case .failed = state {
                self?.queue.asyncAfter(deadline: .now() + 1) { self?.connectUpstream() }
            }
        }
        c.start(queue: queue)
        upstream = c
        receive(on: c)
    }

    private func receive(on c: NWConnection) {
        c.receiveMessage { [weak self] data, _, _, error in
            guard let self else { return }
            if let data, data.count >= 12 {
                let bytes = [UInt8](data)
                let id = UInt16(bytes[0]) << 8 | UInt16(bytes[1])
                if let p = self.pending.removeValue(forKey: id) {
                    self.packetFlow.writePackets([p.query.replyPacket(payload: bytes)],
                                                 withProtocols: [AF_INET as NSNumber])
                }
            }
            if error == nil { self.receive(on: c) }
        }
    }

    private func flushCount() {
        guard unflushedBlocks > 0 else { return }
        Shared.blockedCount += unflushedBlocks
        unflushedBlocks = 0
    }
}
