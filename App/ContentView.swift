import SwiftUI
import SafariServices

struct ContentView: View {
    @State private var ads = Shared.adsEnabled
    @State private var whitelist = Shared.whitelist
    @State private var extensionOn: Bool? = nil
    @State private var safariError: String?
    #if DNS
    @State private var dnsAllow = Shared.dnsAllowlist
    #if VPN
    @State private var blockedCount = Shared.blockedCount
    #endif
    @StateObject private var dns = DNSManager()
    #endif
    #if FULL
    @State private var rulesVersion = RuleUpdater.currentVersion
    @State private var rulesChecked = RuleUpdater.lastChecked
    @State private var updating = false
    @State private var updateMessage: String?
    #endif
    @Environment(\.scenePhase) private var phase

    var body: some View {
        NavigationStack {
            Form {
                Section("広告ブロック") {
                    switch extensionOn {
                    case .some(true) where ads || !Shared.hasSharedSettings:
                        Label("広告をブロックしています", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                    case .some(true):
                        Label("オフ中（広告は表示されます）", systemImage: "pause.circle.fill").foregroundStyle(.secondary)
                    case .some(false):
                        Label("まだ有効になっていません", systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                        if !Self.canOpenExtensionSettings {
                            Text("下のボタンで設定アプリが開いたら、「アプリ」に戻って「Safari」→「拡張機能」で「もぐもぐ」をオンにしてください。").font(.footnote)
                        }
                    case nil:
                        ProgressView()
                    }
                    if Shared.hasSharedSettings {
                        Toggle("広告をブロック", isOn: $ads.animation())
                            .tint(.green)
                            .onChange(of: ads) { Shared.adsEnabled = $0; reloadSafari() }
                    } else {
                        Button("ルールを再読み込み") { reloadSafari() }
                    }
                    Button {
                        openExtensionSettings()
                    } label: {
                        Label(Self.canOpenExtensionSettings ? "拡張機能の設定を開く" : "設定アプリを開く", systemImage: "gear")
                    }
                    if let safariError {
                        Text(safariError).font(.footnote).foregroundStyle(.red)
                    }
                }

                #if DNS
                Section {
                    Toggle("DNSブロック", isOn: Binding(
                        get: { dns.isOn },
                        set: { on in Task { await dns.setEnabled(on) } }
                    ))
                    LabeledContent("状態", value: dns.statusText)
                    #if VPN
                    LabeledContent("ブロック数", value: "\(blockedCount)")
                    #else
                    if dns.needsSelection {
                        Text("設定 → 一般 → VPNとデバイス管理 → DNS で「もぐもぐ」を選択してください。")
                            .font(.footnote)
                    }
                    #endif
                    if let msg = dns.errorMessage {
                        Text(msg).font(.footnote).foregroundStyle(.red)
                    }
                } header: {
                    Text("DNSブロック（Safari以外のアプリ）")
                } footer: {
                    #if VPN
                    Text("判定はすべて端末内で行い、閲覧先を外部に送信しません。初回は「VPN構成の追加」を許可してください。")
                    #else
                    Text("名前解決（DNS）を暗号化して AdGuard DNS に問い合わせ、広告ドメインを止めます。DNS許可リストのドメインは通常のDNSで解決します。")
                    #endif
                }

                #endif

                #if FULL
                Section {
                    LabeledContent("ルールの版", value: Self.format(rulesVersion))
                    LabeledContent("最終確認", value: rulesChecked.map(Self.dateText) ?? "—")
                    Button {
                        Task { await updateRules(force: true) }
                    } label: {
                        if updating { ProgressView() } else { Text("今すぐ更新") }
                    }
                    .disabled(updating)
                    if let msg = updateMessage {
                        Text(msg).font(.footnote).foregroundStyle(.secondary)
                    }
                } header: {
                    Text("ブロックルール")
                } footer: {
                    Text("アプリを開いたときに自動で確認します（6時間ごと）。")
                }

                DomainListSection(title: "ホワイトリスト", items: $whitelist) {
                    Shared.whitelist = $0; reloadSafari()
                }
                #if DNS
                DomainListSection(title: "DNS許可リスト", items: $dnsAllow) {
                    Shared.dnsAllowlist = $0; dns.reloadAllowlist()
                }
                #endif
                #endif

                AboutSection()
            }
            .navigationTitle("もぐもぐ広告ブロック")
            .onAppear { refresh(); reloadSafari() }
            .onChange(of: phase) { if $0 == .active { refresh() } }
            #if FULL
            .task(id: phase) { if phase == .active { await updateRules(force: false) } }
            #endif
        }
    }

    /// 設定アプリの拡張機能画面へ直接飛べるのは iOS 26.2 以降
    private static var canOpenExtensionSettings: Bool {
        if #available(iOS 26.2, *) { return true }
        return false
    }

    private func openExtensionSettings() {
        if #available(iOS 26.2, *) {
            SFSafariSettings.openExtensionsSettings(forIdentifiers: [Shared.extensionID]) { error in
                if let error {
                    safariError = "設定を開けませんでした: \(error.localizedDescription)"
                }
            }
        } else if let url = URL(string: UIApplication.openSettingsURLString) {
            // 古い iOS は拡張機能の画面へ直接行けないので、設定アプリ（このアプリのページ）を開く
            UIApplication.shared.open(url)
        }
    }

    #if FULL
    private func updateRules(force: Bool) async {
        guard !updating else { return }
        updating = true
        defer {
            updating = false
            rulesVersion = RuleUpdater.currentVersion
            rulesChecked = RuleUpdater.lastChecked
        }
        do {
            if try await RuleUpdater.update(force: force) {
                reloadSafari()
                #if DNS
                dns.reloadList()
                #endif
                updateMessage = "最新のルールに更新しました"
            } else if force {
                updateMessage = "すでに最新です"
            }
        } catch {
            if force { updateMessage = error.localizedDescription }
        }
    }

    private static func format(_ version: Int) -> String {
        version > 0 ? dateText(Date(timeIntervalSince1970: TimeInterval(version))) : "同梱版"
    }

    private static func dateText(_ date: Date) -> String {
        date.formatted(date: .abbreviated, time: .shortened)
    }
    #endif

    private func reloadSafari() {
        SFContentBlockerManager.reloadContentBlocker(withIdentifier: Shared.extensionID) { error in
            DispatchQueue.main.async {
                safariError = error.map { "ルールの読み込みに失敗: \(($0 as NSError).localizedDescription)" }
            }
            refresh()
        }
    }

    #if targetEnvironment(simulator)
    private static let screenshotMode = ProcessInfo.processInfo.arguments.contains("-screenshot")
    #endif

    private func refresh() {
        #if DNS
        Task { await dns.load() }
        #endif
        SFContentBlockerManager.getStateOfContentBlocker(withIdentifier: Shared.extensionID) { s, _ in
            DispatchQueue.main.async {
                extensionOn = s?.isEnabled ?? false
                #if targetEnvironment(simulator)
                // App Store 用スクリーンショット撮影時（シミュレーターで拡張を有効にできないため）
                if Self.screenshotMode { extensionOn = true; safariError = nil }
                #endif
                #if FULL
                #if VPN
                blockedCount = Shared.blockedCount
                #endif
                #endif
            }
        }
    }
}

/// ドメインの一覧と追加欄
struct DomainListSection: View {
    let title: String
    @Binding var items: [String]
    let onChange: ([String]) -> Void
    @State private var newDomain = ""
    @State private var inputError: String?

    var body: some View {
        Section {
            ForEach(items, id: \.self) { Text($0) }
                .onDelete { items.remove(atOffsets: $0); onChange(items) }
            HStack {
                TextField("example.com またはページのURL", text: $newDomain)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.URL)
                    .onSubmit(add)
                Button("追加", action: add)
            }
            if let inputError {
                Text(inputError).font(.footnote).foregroundStyle(.red)
            }
        } header: {
            Text(title)
        } footer: {
            Text("サイトのURLを貼り付けても、ドメイン（例: example.com）だけが登録されます。サブドメインも含みます。")
        }
        .onAppear(perform: migrate)
    }

    private func add() {
        guard !newDomain.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        guard let d = Shared.normalizeDomain(newDomain) else {
            inputError = "ドメインを読み取れませんでした（例: example.com）"
            return
        }
        inputError = nil
        newDomain = ""
        guard !items.contains(d) else { return }
        items.append(d); onChange(items)
    }

    /// 以前の版で URL のまま保存された項目をドメインに直す
    private func migrate() {
        var fixed: [String] = []
        for item in items {
            let d = Shared.normalizeDomain(item) ?? item
            if !fixed.contains(d) { fixed.append(d) }
        }
        if fixed != items { items = fixed; onChange(items) }
    }
}
