import AppKit
import BrowserCore
import DesignSystem
import SwiftUI
import WebEngine
import WebKit

/// What a window shows while the panic button is on: one calm, real page with a quiet address above it, and no
/// sidebar or tabs. It looks like Wisp in Focus. The same key (or Window ▸ End Panic) brings everything back.
struct PanicCoverView: View {
    let model: BrowserWindowModel
    let cover: PanicCover

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        VStack(spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: "lock.fill").font(.system(size: 9, weight: .semibold))
                Text(cover.page.url.host(percentEncoded: false) ?? cover.page.title)
                    .font(.system(size: 12, weight: .medium))
            }
            .foregroundStyle(.secondary)
            .padding(.horizontal, 12)
            .frame(height: 24)
            .background(Capsule().fill(Color.primary.opacity(0.06)))
            .frame(maxWidth: .infinity)
            .frame(height: 32)
            PanicPageView(url: cover.page.url, dataStore: model.profile.dataStore)
                .clipShape(shape)
                .overlay(shape.strokeBorder(Color.primary.opacity(0.06), lineWidth: 1))
                .wispShadow(radius: 10, y: 3, opacity: 0.09)
        }
        .padding(.horizontal, 8)
        .padding(.bottom, 8)
        .padding(.top, 2)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(WindowBackdrop(theme: model.theme))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(cover.page.title)
    }
}

/// The cover's page: a plain web view in the window's profile (so a signed-in Google Docs looks like yours), made
/// when the panic starts and gone when it ends.
private struct PanicPageView: NSViewRepresentable {
    let url: URL
    let dataStore: WKWebsiteDataStore

    func makeNSView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = dataStore
        configuration.applicationNameForUserAgent = UserAgent.applicationName
        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.load(URLRequest(url: url))
        return webView
    }

    func updateNSView(_ webView: WKWebView, context: Context) {}
}
