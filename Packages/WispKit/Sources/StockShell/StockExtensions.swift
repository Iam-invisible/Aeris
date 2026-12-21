import BrowserCore
import Extensions
import SwiftUI
import WebEngine
import WebKit

@MainActor
final class StockTab: NSObject, WKWebExtensionTab {
    weak var owner: StockWindow?
    weak var tab: TabWebController?
    init(_ tab: TabWebController, window: StockWindow) { self.tab = tab; owner = window }
    func window(for context: WKWebExtensionContext) -> (any WKWebExtensionWindow)? { owner }
    func webView(for context: WKWebExtensionContext) -> WKWebView? {
        guard let page = tab?.webView, page.configuration.webExtensionController != nil else { return nil }
        return page
    }
    func url(for context: WKWebExtensionContext) -> URL? { tab?.tab.url }
    func title(for context: WKWebExtensionContext) -> String? { tab?.tab.displayTitle }
    func isSelected(for context: WKWebExtensionContext) -> Bool { tab === owner?.current }
    func indexInWindow(for context: WKWebExtensionContext) -> Int { owner?.tabs.firstIndex { $0 === tab } ?? 0 }
    func shouldGrantPermissionsOnUserGesture(for context: WKWebExtensionContext) -> Bool { true }
    func activate(for context: WKWebExtensionContext, completionHandler: @escaping ((any Error)?) -> Void) {
        if let tab { owner?.select(tab) }
        completionHandler(nil)
    }
}

extension StockApplication: WKWebExtensionControllerDelegate {
    func webExtensionController(_ controller: WKWebExtensionController,
                                openWindowsFor extensionContext: WKWebExtensionContext) -> [any WKWebExtensionWindow] {
        windows.filter { !$0.profile.isPrivate }
    }
    func webExtensionController(_ controller: WKWebExtensionController,
                                focusedWindowFor extensionContext: WKWebExtensionContext) -> (any WKWebExtensionWindow)? {
        current?.profile.isPrivate == false ? current : nil
    }
    func webExtensionController(_ controller: WKWebExtensionController, openNewTabUsing configuration: WKWebExtension.TabConfiguration,
                                for extensionContext: WKWebExtensionContext,
                                completionHandler: @escaping ((any WKWebExtensionTab)?, (any Error)?) -> Void) {
        let window = (configuration.window as? StockWindow) ?? windows.first(where: { !$0.profile.isPrivate }) ?? open()
        let tab = window.newTab(configuration.url, background: !configuration.shouldBeActive)
        completionHandler(window.adapters[tab.tab.id], nil)
    }
    func webExtensionController(_ controller: WKWebExtensionController, presentActionPopup action: WKWebExtension.Action,
                                for context: WKWebExtensionContext, completionHandler: @escaping ((any Error)?) -> Void) {
        guard let popover = action.popupPopover, let window = current, !window.profile.isPrivate,
              let view = window.host.contentView else { completionHandler(CocoaError(.userCancelled)); return }
        popover.show(relativeTo: NSRect(x: view.bounds.width-80, y: view.isFlipped ? 30 : view.bounds.height-30, width: 20, height: 15),
                     of: view, preferredEdge: .minY)
        completionHandler(nil)
    }
}

struct StockExtensions: View {
    let service: ExtensionsService
    @State private var address = ""
    @State private var message = ""
    @State private var installing = false
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Extensions").font(.headline)
            Text("Prefer another provider? Choose a compatible Chrome Web Store extension. Some features may be unavailable in WebKit.")
                .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            HStack {
                Button("Get Bitwarden") { install("nngceckbapebfimnlniiiahkandclblb") }
                Button("Get uBlock Origin Lite") { install("ddkjiahejlhfcafbddmgiahcphecmpfh") }
                if installing { ProgressView().controlSize(.small) }
            }.disabled(installing)
            HStack {
                TextField("Chrome Web Store link", text: $address).textFieldStyle(.roundedBorder)
                Button("Review") {
                    if let id = ChromeWebStore.extensionID(from: URL(string: address)) { install(id) }
                    else { message = "Paste a Chrome Web Store extension link." }
                }.disabled(installing || address.isEmpty)
            }
            if !message.isEmpty { Text(message).foregroundStyle(.secondary) }
            ForEach(service.records) { record in
                HStack {
                    Text(record.name)
                    if let problem = service.problems[record.id] { Text(problem).foregroundStyle(.red) }
                    Spacer()
                    Toggle("Enabled", isOn: Binding(get: { record.isEnabled }, set: { enabled in
                        Task { await service.setEnabled(record.id, enabled) }
                    })).toggleStyle(.switch).controlSize(.small)
                    Button("Remove") { Task { await service.remove(record.id) } }
                }
            }
        }
    }
    private func install(_ id: String) {
        guard !service.isInstalled(id) else { message = "Already installed."; return }
        installing = true
        message = ""
        Task {
            defer { installing = false }
            do {
                let prepared = try await service.prepareWebStoreInstall(id: id)
                let alert = NSAlert()
                alert.messageText = "Add \(prepared.name)?"
                alert.informativeText = prepared.permissionLines.joined(separator: "\n")
                alert.addButton(withTitle: "Add extension")
                alert.addButton(withTitle: "Cancel")
                guard alert.runModal() == .alertFirstButtonReturn else { service.discard(prepared); return }
                await service.finishInstall(prepared)
                message = service.problems[id] ?? "Open a new tab to use this extension."
            } catch { message = error.localizedDescription }
        }
    }
}
