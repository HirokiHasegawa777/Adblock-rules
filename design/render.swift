import AppKit
import WebKit
// HTMLファイルを指定サイズで描画して不透明PNGにする: render2 in.html out.png W H
let a = CommandLine.arguments
let inURL = URL(fileURLWithPath: a[1]), out = a[2]
let W = Int(a[3])!, H = Int(a[4])!
let web = WKWebView(frame: NSRect(x: 0, y: 0, width: W, height: H))
class D: NSObject, WKNavigationDelegate {
    func webView(_ w: WKWebView, didFinish n: WKNavigation!) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
            let c = WKSnapshotConfiguration(); c.snapshotWidth = NSNumber(value: W)
            w.takeSnapshot(with: c) { img, err in
                guard let img, let cg = img.cgImage(forProposedRect: nil, context: nil, hints: nil) else { print(err!); exit(1) }
                let ctx = CGContext(data: nil, width: W, height: H, bitsPerComponent: 8, bytesPerRow: 0,
                                    space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
                ctx.draw(cg, in: CGRect(x: 0, y: 0, width: W, height: H))
                let rep = NSBitmapImageRep(cgImage: ctx.makeImage()!)
                try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
                print("ok", out.split(separator: "/").last!, rep.pixelsWide, rep.pixelsHigh)
                exit(0)
            }
        }
    }
}
let d = D(); web.navigationDelegate = d
web.loadFileURL(inURL, allowingReadAccessTo: inURL.deletingLastPathComponent())
NSApplication.shared.run()
