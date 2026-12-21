import BrowserCore
import Foundation
import Testing
import WebKit
@testable import WebEngine

@MainActor
@Suite(.serialized)
struct PrivacyWebTests {
    @Test func isolatedWindowsHaveDistinctEphemeralStores() {
        let one = WebProfile.makePrivate(disposable: true)
        let two = WebProfile.makePrivate(disposable: true)
        let first = one.makeConfiguration(), second = two.makeConfiguration()
        #expect(one.isPrivate && one.isDisposable && !WebProfile.makePrivate().isDisposable)
        #expect(!first.websiteDataStore.isPersistent)
        #expect(first.websiteDataStore !== second.websiteDataStore)
        #expect(first.websiteDataStore === one.makeConfiguration().websiteDataStore)
        #expect(first.webExtensionController == nil)
    }

    @Test func clipboardHookPreservesReceiverAndResultsWithoutSendingContents() async throws {
        let web = WKWebView(frame: .zero, configuration: WebProfile.makePrivate().makeConfiguration())
        web.loadSimulatedRequest(URLRequest(url: URL(string: "https://example.test/")!), responseHTML: "<!doctype html>")
        for _ in 0..<200 where web.isLoading { try await Task.sleep(for: .milliseconds(20)) }
        let result = try await web.evaluateJavaScript("""
        (() => {
          const calls = [];
          const window = { webkit: {messageHandlers: {wispClipboardNotice: {
            postMessage: op => {calls.push(op); return Promise.resolve();}
          }}} };
          class FakeClipboard {
            readText() { return this.value; }
            writeText(s) { this.value = s; return 7; }
          }
          const globalThis = {Clipboard: FakeClipboard};
          \(ClipboardNotice.source)
          const c = new FakeClipboard();
          if (c.writeText('sample') !== 7 || c.readText() !== 'sample') return ['broken'];
          c.readText();
          return calls;
        })()
        """)
        #expect(result as? [String] == ["write", "read"])
    }
}
