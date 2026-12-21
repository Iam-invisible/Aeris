import AppKit
import SwiftUI

/// Sharing as Wisp menu rows (AirDrop, Messages, Mail, Notes, Reminders, Copy), in place of macOS's share sheet.
///
/// Why: the share sheet is a macOS pop-up with app icons in color; Wisp's menu keeps the same ways to share in
/// Wisp's look, with plain line icons. Each row uses macOS's own sharing service, so AirDrop and the rest work as
/// usual; "More…" still opens macOS's sheet for everything else (extensions, other apps).
@MainActor
public enum WispShare {
    private static let services: [(name: NSSharingService.Name, title: String, symbol: String)] = [
        (.sendViaAirDrop, "AirDrop", "dot.radiowaves.left.and.right"),
        (.composeMessage, "Messages", "message"),
        (.composeEmail, "Mail", "envelope"),
        (NSSharingService.Name("com.apple.Notes.SharingExtension"), "Notes", "note.text"),
        (NSSharingService.Name("com.apple.reminders.sharingextension"), "Reminders", "checklist"),
    ]

    /// Rows for sharing `items` (URLs, strings, images, file URLs). `moreFrom` is where macOS's share sheet opens
    /// for "More…" (a view and a rectangle in it); nil leaves "More…" out.
    public static func items(for items: [Any], moreFrom anchor: (view: NSView, rect: NSRect)? = nil) -> [WispMenuItem] {
        var rows: [WispMenuItem] = []
        for entry in services {
            guard let service = NSSharingService(named: entry.name), service.canPerform(withItems: items) else { continue }
            rows.append(.action(entry.title, systemImage: entry.symbol) { service.perform(withItems: items) })
        }
        if let copyable = copyText(items) {
            rows.append(.action("Copy", systemImage: "doc.on.doc") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(copyable, forType: .string)
            })
        }
        if let anchor {
            rows.append(.separator)
            rows.append(.action("More…", systemImage: "ellipsis") {
                let picker = NSSharingServicePicker(items: items)
                picker.show(relativeTo: anchor.rect, of: anchor.view, preferredEdge: .minY)
            })
        }
        return rows
    }

    private static func copyText(_ items: [Any]) -> String? {
        let strings = items.compactMap { item -> String? in
            if let url = item as? URL { return url.isFileURL ? nil : url.absoluteString }
            return item as? String
        }
        return strings.isEmpty ? nil : strings.joined(separator: "\n")
    }
}

/// A share button that opens Wisp's share menu (`WispShare`) as a Wisp card, in place of `ShareLink`.
public struct WispShareButton<Label: View>: View {
    let items: () -> [Any]
    let label: Label
    @State private var anchorView: NSView?

    public init(items: @escaping () -> [Any], @ViewBuilder label: () -> Label) {
        self.items = items
        self.label = label()
    }

    public var body: some View {
        let items = items
        Button {
            guard let view = anchorView, let window = view.window else { return }
            let frame = view.convert(view.bounds, to: nil)
            WispMenuCenter.show(WispShare.items(for: items(), moreFrom: (view, view.bounds)),
                                at: CGPoint(x: frame.minX, y: frame.minY - 4), in: window)
        } label: {
            label
        }
        .background(ViewGrabber { anchorView = $0 })
        .accessibilityHint("Shows ways to share")
    }
}

/// Hands back the AppKit view behind a SwiftUI view (to place menus next to it).
private struct ViewGrabber: NSViewRepresentable {
    let grab: @MainActor (NSView) -> Void

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        DispatchQueue.main.async { grab(view) }
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {}
}
