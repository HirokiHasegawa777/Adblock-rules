import Foundation

/// ドメイン単位のブロック判定。登録ドメインのサブドメインもすべて対象にする。
/// NetworkExtension はメモリ上限（約50MB）が厳しいため、Set ではなく
/// ソート済みファイルをそのまま保持して二分探索する（約20万件で5MB程度）。
struct DomainFilter {
    private var bytes: [UInt8] = []
    private var starts: [Int32] = []   // 各行の先頭オフセット
    private var allowed = Set<String>()

    mutating func load() {
        if let url = Shared.ruleURL("dns_blocklist", "txt", bundle: .main),
           let data = try? Data(contentsOf: url) {
            bytes = [UInt8](data)
            starts = [0]
            starts.reserveCapacity(bytes.count / 20)
            for (i, b) in bytes.enumerated() where b == 0x0A && i + 1 < bytes.count {
                starts.append(Int32(i + 1))
            }
        }
        reloadAllowlist()
    }

    mutating func reloadAllowlist() {
        allowed = Set(Shared.dnsAllowlist.map { $0.lowercased() })
    }

    func isBlocked(_ name: String) -> Bool {
        let labels = name.split(separator: ".")
        guard labels.count >= 2 else { return false }
        // a.b.ads.com → a.b.ads.com, b.ads.com, ads.com
        let suffixes = (0..<(labels.count - 1)).map { labels[$0...].joined(separator: ".") }
        if suffixes.contains(where: allowed.contains) { return false }
        return suffixes.contains { listContains(Array($0.utf8)) }
    }

    private func listContains(_ key: [UInt8]) -> Bool {
        var lo = 0, hi = starts.count - 1
        while lo <= hi {
            let mid = (lo + hi) / 2
            let c = compare(key, line: mid)
            if c == 0 { return true }
            if c < 0 { hi = mid - 1 } else { lo = mid + 1 }
        }
        return false
    }

    /// key と mid 行目をバイト順で比較（-1 / 0 / 1）
    private func compare(_ key: [UInt8], line: Int) -> Int {
        var p = Int(starts[line])
        var end = line + 1 < starts.count ? Int(starts[line + 1]) : bytes.count
        while end > p && (bytes[end - 1] == 0x0A || bytes[end - 1] == 0x0D) { end -= 1 }
        for k in key {
            if p == end { return 1 }
            let b = bytes[p]
            if k != b { return k < b ? -1 : 1 }
            p += 1
        }
        return p == end ? 0 : -1
    }
}
