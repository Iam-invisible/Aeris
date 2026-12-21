import Foundation
import WebEngine
import WebKit

/// Downloads started by Wisp itself rather than by a page (Retry in the downloads list).
extension BrowserWindowModel {
    /// Downloads a file using one of this window's web views, so it gets the window's cookies and privacy.
    /// With no page open, a new tab loads the address; WebKit turns it into a download and the tab closes.
    func startDownload(_ url: URL) {
        let webView = selectedTab.flatMap { liveWebView(for: $0.id) }
            ?? allTabs.lazy.compactMap { self.liveWebView(for: $0.id) }.first
        guard let webView else {
            controller(for: openNewTab(url: nil)).load(url)
            return
        }
        webView.startDownload(using: URLRequest(url: url)) { download in
            DownloadManager.shared.adopt(download, from: webView)
        }
        showsDownloads = true
    }
}
