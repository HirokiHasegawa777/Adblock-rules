import Foundation

final class ContentBlockerRequestHandler: NSObject, NSExtensionRequestHandling {
    func beginRequest(with context: NSExtensionContext) {
        let data = Shared.buildRules(bundle: .main)
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("rules.json")
        try? data.write(to: tmp, options: .atomic)
        let item = NSExtensionItem()
        if let provider = NSItemProvider(contentsOf: tmp) { item.attachments = [provider] }
        context.completeRequest(returningItems: [item])
    }
}
