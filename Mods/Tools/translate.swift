import SwiftUI
import WebKit

struct Tool: View {
    let page: WKWebView?
    let directory: URL
    @State private var model = PageTranslationModel()

    var body: some View {
        VStack(spacing: 12) {
            PageTranslationHost(model: model)
            if let page {
                Text("Translate into your Mac’s preferred language.")
                switch model.state(for: page) {
                case .preparing: ProgressView()
                case .translating(let fraction): ProgressView(value: fraction)
                case .failed(let message): Text(message)
                case .translated: Button("Show original") { model.showOriginal(page) }
                case .idle: Button("Translate") { model.translate(page, from: nil) }
                }
            } else { Text("Open a page to translate.") }
        }.onDisappear { if let page { model.showOriginal(page) } }
    }
}
