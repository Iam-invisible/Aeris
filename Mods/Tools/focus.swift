import SwiftUI
import WebKit

struct Tool: View {
    let page: WKWebView?
    let directory: URL
    var body: some View {
        Button("Hide browser controls") {
            guard let window = page?.window else { return }
            NotificationCenter.default.post(name: .init("WispHideChrome"), object: window)
        }.disabled(page == nil)
        Text("Press Escape to bring them back.")
    }
}
