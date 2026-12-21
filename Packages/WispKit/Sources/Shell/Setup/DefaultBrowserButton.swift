import AppKit
import BrowserCore
import DesignSystem
import SwiftUI

/// "Make Wisp your default" and what macOS said. Used in setup and Settings ▸ General.
struct DefaultBrowserButton: View {
    var prominent = false
    @State private var status: String?
    @State private var isDefault = DefaultBrowserButton.isDefaultNow

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if isDefault {
                Label("\(Brand.name) is your default browser.", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.green)
            } else if prominent {
                Button("Make \(Brand.name) your default", action: makeDefault)
                    .buttonStyle(.wispPrimary)
                    .controlSize(.large)
                    .fixedSize()
            } else {
                Button("Make \(Brand.name) your default", action: makeDefault)
            }
            if let status, !isDefault {
                Text(status).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private static var isDefaultNow: Bool {
        guard let url = URL(string: "https://example.com"),
              let app = NSWorkspace.shared.urlForApplication(toOpen: url) else { return false }
        return app.standardizedFileURL == Bundle.main.bundleURL.standardizedFileURL
    }

    private func makeDefault() {
        Task { @MainActor in
            do {
                // macOS asks the user to confirm.
                try await NSWorkspace.shared.setDefaultApplication(at: Bundle.main.bundleURL, toOpenURLsWithScheme: "http")
                isDefault = Self.isDefaultNow
                if !isDefault { status = "macOS didn't change the default browser." }
            } catch {
                status = "macOS didn't change the default browser: \(error.localizedDescription)"
            }
        }
    }
}
