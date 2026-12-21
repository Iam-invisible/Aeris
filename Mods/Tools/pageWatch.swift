import SwiftUI
import WebKit

struct Tool: View {
    let page: WKWebView?
    let directory: URL
    @State private var result = "Select text on the page and start watching."
    @State private var watching = false
    var body: some View {
        VStack(spacing: 12) {
            Text(result).textSelection(.enabled)
            Button(watching ? "Stop watching" : "Watch selection") { watching.toggle() }.disabled(page == nil)
        }.task(id: watching) {
            guard watching, let page else { return }
            let world = WKContentWorld.world(name: "WispWatch")
            guard let text = try? await page.evaluateJavaScript("globalThis.target = getSelection()?.anchorNode?.parentElement; target?.innerText?.slice(0,400)", in: nil, contentWorld: world) as? String else {
                watching = false
                return
            }
            result = "Watching “" + text + "”"
            while !Task.isCancelled {
                do {
                    try await Task.sleep(for: .seconds(3))
                    let latest = try await page.evaluateJavaScript("target?.isConnected ? target.innerText.slice(0,400) : null", in: nil, contentWorld: world) as? String
                    guard let latest else { break }
                    if latest != text { result = "Changed to “" + latest + "”"; NSSound.beep(); watching = false; return }
                } catch { break }
            }
            if !Task.isCancelled { result = "That text is no longer on the page."; watching = false }
        }
    }
}
