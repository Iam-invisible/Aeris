import SwiftUI
import WebKit

struct Tool: View {
    let page: WKWebView?
    let directory: URL
    @State private var status = ""
    var body: some View {
        VStack {
            Button("Save visible page as PNG…") {
                Task {
                    guard let page else { return }
                    do {
                        let shot = try await page.takeSnapshot(configuration: nil)
                        guard let data = shot.tiffRepresentation, let png = NSBitmapImageRep(data: data)?.representation(using: .png, properties: [:]) else { throw CocoaError(.fileWriteUnknown) }
                        let panel = NSSavePanel()
                        panel.nameFieldStringValue = "Screenshot.png"
                        if panel.runModal() == .OK, let url = panel.url {
                            try png.write(to: url, options: .atomic)
                            status = "Saved."
                        }
                    } catch { status = error.localizedDescription }
                }
            }.disabled(page == nil)
            Text(status)
        }
    }
}
