import SwiftUI
import WebKit

struct Tool: View {
    let page: WKWebView?
    let directory: URL
    @State private var address = ""
    @State private var site: URL?
    var body: some View {
        VStack {
            TextField("Website address", text: $address).onSubmit {
                let url = URL(string: address.contains("://") ? address : "https://" + address)
                if url?.scheme == "https", url?.host != nil { site = url }
            }
            if let site { SidePage(url: site).id(site) }
            else { Text("Open an HTTPS site beside your tab.") }
        }
    }
}

private struct SidePage: NSViewRepresentable {
    let url: URL
    func makeNSView(context: Context) -> WKWebView {
        let view = WKWebView()
        view.allowsBackForwardNavigationGestures = true
        view.load(URLRequest(url: url))
        return view
    }
    func updateNSView(_ view: WKWebView, context: Context) {}
}
