import SwiftUI

/// プライバシーポリシーとライセンス表記
enum AppLinks {
    static let privacy = URL(string: "https://hirokihasegawa777.github.io/Adblock-rules/privacy.html")!
    static let source = URL(string: "https://github.com/HirokiHasegawa777/Adblock-rules")!
    static let adguardFilters = URL(string: "https://github.com/AdguardTeam/AdGuardFilters")!
}

struct AboutSection: View {
    var body: some View {
        Section("このアプリについて") {
            LabeledContent("バージョン", value: Self.version)
            Link("プライバシーポリシー", destination: AppLinks.privacy)
            NavigationLink("ライセンス") { LicenseView() }
        }
    }

    private static var version: String {
        let info = Bundle.main.infoDictionary
        let v = info?["CFBundleShortVersionString"] as? String ?? "-"
        let b = info?["CFBundleVersion"] as? String ?? "-"
        return "\(v) (\(b))"
    }
}

struct LicenseView: View {
    var body: some View {
        List {
            Section {
                Text("""
                広告ブロックの規則は、AdGuard が公開しているフィルター（AdGuard Base filter、AdGuard Japanese filter）を \
                コンテンツブロッカー用に変換したものです。これらのフィルターは GNU General Public License v3（GPLv3）で提供されており、\
                変換後の規則も GPLv3 に従います。
                """)
                .font(.callout)
                Link("AdGuard Filters（原本）", destination: AppLinks.adguardFilters)
                Link("変換後の規則と変換ツール（ソース）", destination: AppLinks.source)
            } header: {
                Text("ブロック規則")
            } footer: {
                Text("Copyright © AdGuard Software Limited")
            }

            Section("GNU General Public License v3") {
                Text(Self.gplText)
                    .font(.system(.caption2, design: .monospaced))
                    .textSelection(.enabled)
            }
        }
        .navigationTitle("ライセンス")
        .navigationBarTitleDisplayMode(.inline)
    }

    private static var gplText: String {
        guard let url = Bundle.main.url(forResource: "LICENSE-GPLv3", withExtension: "txt"),
              let text = try? String(contentsOf: url) else {
            return "https://www.gnu.org/licenses/gpl-3.0.html"
        }
        return text
    }
}
