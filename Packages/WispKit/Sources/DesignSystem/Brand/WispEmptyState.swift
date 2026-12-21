import SwiftUI

/// "Nothing here yet" in Wisp's voice: a symbol in the brand gradient, a heading in the brand type and a short
/// line, over a few faint wind lines.
///
/// Why: empty lists (history, archived tabs, saved passwords) and searches that find nothing are brand moments
/// too. This replaces `ContentUnavailableView` everywhere in Wisp.
public struct WispEmptyState: View {
    let title: String
    let message: String?
    let systemImage: String

    public init(_ title: String, systemImage: String, message: String? = nil) {
        self.title = title
        self.message = message
        self.systemImage = systemImage
    }

    public var body: some View {
        VStack(spacing: 10) {
            Image(systemName: systemImage)
                .font(.system(size: 30, weight: .medium))
                .foregroundStyle(WispPalette.ink)
                .frame(height: 38)
            Text(title)
                .wispTitleFont(16)
                .multilineTextAlignment(.center)
            if let message {
                Text(message)
                    .font(.wispTagline(13))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: 320)
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            WispStreamlines(tint: WispPalette.line, count: 7, strength: 0.6)
                .frame(maxHeight: 220)
        }
        .accessibilityElement(children: .combine)
    }
}
