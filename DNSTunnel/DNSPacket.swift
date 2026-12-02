import Foundation

/// トンネルに届いた IPv4/UDP の DNS クエリ
struct DNSQuery {
    let srcIP: [UInt8]      // 問い合わせ元（iPhone 側）
    let dstIP: [UInt8]      // 仮想DNSサーバー（198.18.0.1）
    let srcPort: UInt16
    let dstPort: UInt16
    let dns: [UInt8]        // DNS メッセージ本体
    let name: String        // 小文字化したドメイン名
    let questionEnd: Int    // 質問セクションの終端オフセット

    var id: UInt16 { UInt16(dns[0]) << 8 | UInt16(dns[1]) }

    /// IPパケットを解析する。DNSクエリでなければ nil
    static func parse(_ packet: Data) -> DNSQuery? {
        let p = [UInt8](packet)
        guard p.count >= 28, p[0] >> 4 == 4, p[9] == 17 else { return nil } // IPv4 + UDP
        let ihl = Int(p[0] & 0x0f) * 4
        let total = min(Int(p[2]) << 8 | Int(p[3]), p.count)
        guard ihl >= 20, total >= ihl + 8 + 12 else { return nil }

        let srcPort = UInt16(p[ihl]) << 8 | UInt16(p[ihl + 1])
        let dstPort = UInt16(p[ihl + 2]) << 8 | UInt16(p[ihl + 3])
        guard dstPort == 53 else { return nil }

        let dns = Array(p[(ihl + 8)..<total])
        guard dns[2] & 0x80 == 0 else { return nil }                  // QR=0（問い合わせ）
        guard (UInt16(dns[4]) << 8 | UInt16(dns[5])) >= 1 else { return nil } // QDCOUNT

        // QNAME を読む
        var labels: [String] = []
        var i = 12
        while i < dns.count {
            let len = Int(dns[i])
            if len == 0 { break }
            guard len & 0xC0 == 0, i + 1 + len <= dns.count else { return nil }
            labels.append(String(decoding: dns[(i + 1)...(i + len)], as: UTF8.self))
            i += 1 + len
        }
        let questionEnd = i + 1 + 4 // 終端の0 + QTYPE + QCLASS
        guard i < dns.count, questionEnd <= dns.count else { return nil }

        return DNSQuery(srcIP: Array(p[12..<16]), dstIP: Array(p[16..<20]),
                        srcPort: srcPort, dstPort: dstPort, dns: dns,
                        name: labels.joined(separator: ".").lowercased(),
                        questionEnd: questionEnd)
    }

    /// ブロック用の NXDOMAIN 応答
    func blockedResponse() -> Data {
        var r = Array(dns[0..<questionEnd])
        r[2] = 0x80 | (dns[2] & 0x01)   // QR=1, RD はクエリから引き継ぐ
        r[3] = 0x80 | 0x03              // RA=1, RCODE=NXDOMAIN
        r[4] = 0; r[5] = 1              // QDCOUNT=1
        for k in 6..<12 { r[k] = 0 }    // AN/NS/AR = 0
        return replyPacket(payload: r)
    }

    /// 上流からの応答を、問い合わせ元へ返すIPパケットに包む
    func replyPacket(payload: [UInt8]) -> Data {
        var out = payload
        out[0] = dns[0]; out[1] = dns[1] // 元のIDに戻す
        return DNSQuery.ipv4UDP(src: dstIP, dst: srcIP, srcPort: dstPort, dstPort: srcPort, payload: out)
    }

    static func ipv4UDP(src: [UInt8], dst: [UInt8], srcPort: UInt16, dstPort: UInt16, payload: [UInt8]) -> Data {
        let udpLen = 8 + payload.count
        let total = 20 + udpLen
        var h: [UInt8] = [0x45, 0, UInt8(total >> 8), UInt8(total & 0xff),
                          0, 0, 0x40, 0, 64, 17, 0, 0] + src + dst
        var sum: UInt32 = 0
        for k in stride(from: 0, to: 20, by: 2) { sum += UInt32(h[k]) << 8 | UInt32(h[k + 1]) }
        while sum > 0xffff { sum = (sum & 0xffff) + (sum >> 16) }
        let cs = ~UInt16(sum)
        h[10] = UInt8(cs >> 8); h[11] = UInt8(cs & 0xff)
        let udp: [UInt8] = [UInt8(srcPort >> 8), UInt8(srcPort & 0xff),
                            UInt8(dstPort >> 8), UInt8(dstPort & 0xff),
                            UInt8(udpLen >> 8), UInt8(udpLen & 0xff), 0, 0] // IPv4はUDPチェックサム省略可
        return Data(h + udp + payload)
    }
}
