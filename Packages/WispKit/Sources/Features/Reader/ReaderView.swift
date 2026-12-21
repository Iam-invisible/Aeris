import AppKit
import BrowserCore
import DesignSystem
import SwiftUI
import WebEngine
import WebKit

/// Reader on top of a tab: the article in its own script-free web view, with font, size and theme controls.
/// The web view exists only while Reader is open.
public struct ReaderView: View {
    let article: ReaderArticle
    let pageURL: URL
    @Binding var style: ReaderStyle
    let summary: ReaderSummary?
    let openLink: (URL) -> Void
    let close: () -> Void

    /// - Parameter summary: a card shown above the article, or nil for none.
    public init(article: ReaderArticle, pageURL: URL, style: Binding<ReaderStyle>, summary: ReaderSummary? = nil,
                openLink: @escaping (URL) -> Void, close: @escaping () -> Void) {
        self.article = article
        self.pageURL = pageURL
        self.summary = summary
        _style = style
        self.openLink = openLink
        self.close = close
    }

    /// The bar follows the page's colors (light on light and sepia pages), not the window's.
    @ViewBuilder
    private var controls: some View {
        switch style.theme {
        case .automatic: ReaderControls(style: $style, close: close)
        case .light, .sepia: ReaderControls(style: $style, close: close).environment(\.colorScheme, .light)
        case .dark: ReaderControls(style: $style, close: close).environment(\.colorScheme, .dark)
        }
    }

    @Environment(\.colorScheme) private var colorScheme

    /// The page's background color, shown behind the web view until its first paint so opening Reader
    /// doesn't flash the web view's default (dark in dark mode) background.
    private var pageBackground: Color {
        switch style.theme {
        case .light: Color(red: 0.988, green: 0.988, blue: 0.98)
        case .sepia: Color(red: 0.969, green: 0.937, blue: 0.878)
        case .dark: Color(red: 0.11, green: 0.11, blue: 0.118)
        case .automatic: colorScheme == .dark ? Color(red: 0.11, green: 0.11, blue: 0.118)
                                              : Color(red: 0.988, green: 0.988, blue: 0.98)
        }
    }

    public var body: some View {
        ReaderWebView(article: article, pageURL: pageURL, style: style, summary: summary, openLink: openLink)
            .background(pageBackground)
            .overlay(alignment: .topTrailing) {
                controls
                    .padding(14)
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Reader")
    }
}

/// The floating "Aa" bar: font, smaller, bigger, theme, close.
private struct ReaderControls: View {
    @Binding var style: ReaderStyle
    let close: () -> Void

    var body: some View {
        HStack(spacing: 4) {
            Button {
                style.font = style.font == .serif ? .sansSerif : .serif
            } label: {
                Text("Aa").font(.system(size: 13, weight: .semibold, design: style.font == .serif ? .serif : .default))
                    .frame(width: 28, height: 24)
            }
            .wispHelp(style.font == .serif ? "Use a sans serif font" : "Use a serif font")
            .accessibilityLabel("Font: \(style.font.displayName)")
            WispDivider(.vertical).frame(height: 16)
            Button { style = style.resized(by: -1) } label: {
                Image(systemName: "textformat.size.smaller").frame(width: 26, height: 24)
            }
            .wispHelp("Smaller text")
            .accessibilityLabel("Smaller text")
            .disabled(style.textSize == ReaderStyle.textSizes.first)
            Button { style = style.resized(by: 1) } label: {
                Image(systemName: "textformat.size.larger").frame(width: 26, height: 24)
            }
            .wispHelp("Bigger text")
            .accessibilityLabel("Bigger text")
            .disabled(style.textSize == ReaderStyle.textSizes.last)
            WispDivider(.vertical).frame(height: 16)
            ForEach(ReaderStyle.Theme.allCases) { theme in
                Button { style.theme = theme } label: {
                    ThemeDot(theme: theme, isSelected: style.theme == theme)
                }
                .wispHelp(theme.displayName)
                .accessibilityLabel("\(theme.displayName) theme")
                .accessibilityAddTraits(style.theme == theme ? [.isSelected] : [])
            }
            WispDivider(.vertical).frame(height: 16)
            Button(action: close) {
                Image(systemName: "xmark").frame(width: 26, height: 24)
            }
            .wispHelp("Close Reader (⇧⌘R)")
            .accessibilityLabel("Close Reader")
        }
        .buttonStyle(.wispText)
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .wispSurface(cornerRadius: 12)
    }
}

private struct ThemeDot: View {
    let theme: ReaderStyle.Theme
    let isSelected: Bool

    var body: some View {
        ZStack {
            switch theme {
            case .automatic:
                Circle().fill(LinearGradient(colors: [Color(white: 0.98), Color(white: 0.98), Color(white: 0.15), Color(white: 0.15)],
                                             startPoint: .leading, endPoint: .trailing))
            case .light: Circle().fill(Color(white: 0.98))
            case .sepia: Circle().fill(Color(red: 0.97, green: 0.94, blue: 0.88))
            case .dark: Circle().fill(Color(white: 0.15))
            }
            Circle().strokeBorder(isSelected ? AnyShapeStyle(.tint) : AnyShapeStyle(Color.primary.opacity(0.2)), lineWidth: isSelected ? 2 : 1)
        }
        .frame(width: 18, height: 18)
        .frame(width: 24, height: 24)
    }
}

/// The article's web view. JavaScript is off for the page itself; the app restyles it in place.
private struct ReaderWebView: NSViewRepresentable {
    let article: ReaderArticle
    let pageURL: URL
    let style: ReaderStyle
    let summary: ReaderSummary?
    let openLink: (URL) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(pageURL: pageURL, openLink: openLink) }

    func makeNSView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        configuration.defaultWebpagePreferences.allowsContentJavaScript = false
        configuration.applicationNameForUserAgent = UserAgent.applicationName
        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.navigationDelegate = context.coordinator
        webView.underPageBackgroundColor = .clear
        webView.alphaValue = 0 // shown once the article has loaded (see the coordinator)
        webView.loadHTMLString(ReaderPage.html(for: article, style: style), baseURL: pageURL)
        context.coordinator.style = style
        context.coordinator.summary = summary
        context.coordinator.animatesSummary = context.environment.wispMotion.allowsAmbientMotion
        return webView
    }

    func updateNSView(_ webView: WKWebView, context: Context) {
        let coordinator = context.coordinator
        coordinator.openLink = openLink
        coordinator.animatesSummary = context.environment.wispMotion.allowsAmbientMotion
        if coordinator.summary != summary {
            coordinator.summary = summary
            if coordinator.hasLoaded {
                webView.evaluateJavaScript(ReaderPage.summaryScript(for: summary, animated: coordinator.animatesSummary))
            }
        }
        guard coordinator.style != style else { return }
        coordinator.style = style
        webView.evaluateJavaScript(ReaderPage.restyleScript(for: style))
    }

    @MainActor
    final class Coordinator: NSObject, WKNavigationDelegate {
        let pageURL: URL
        var openLink: (URL) -> Void
        var style: ReaderStyle?
        var summary: ReaderSummary?
        /// The summary's words breeze in (motion on, Reduce Motion off).
        var animatesSummary = false
        /// The summary card can only be filled in once the article has loaded.
        var hasLoaded = false

        init(pageURL: URL, openLink: @escaping (URL) -> Void) {
            self.pageURL = pageURL
            self.openLink = openLink
        }

        func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
            guard action.navigationType == .linkActivated, let url = action.request.url else { return .allow }
            // Footnotes and other in-article jumps stay in Reader.
            if url.absoluteString.components(separatedBy: "#").first == pageURL.absoluteString.components(separatedBy: "#").first,
               url.fragment != nil {
                return .allow
            }
            openLink(url)
            return .cancel
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            hasLoaded = true
            if summary != nil {
                webView.evaluateJavaScript(ReaderPage.summaryScript(for: summary, animated: animatesSummary))
            }
            webView.alphaValue = 1
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: any Error) {
            webView.alphaValue = 1
        }
    }
}
