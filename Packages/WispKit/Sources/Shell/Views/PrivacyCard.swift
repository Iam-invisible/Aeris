import AppKit
import BrowserCore
import DesignSystem
import Shields
import SwiftUI

/// The weekly privacy card: what Shields blocked these seven days, as an image you can share. Black and white
/// like the brand. Only counts and site names are on it, never what you browsed.
struct PrivacyCardView: View {
    let week: PrivacyWeek
    let ending: Date

    static let size = CGSize(width: 600, height: 340)

    var body: some View {
        ZStack(alignment: .topLeading) {
            LinearGradient(colors: [WispPalette.dusk, WispPalette.night], startPoint: .top, endPoint: .bottom)
            WispStreamlines(tint: .white, count: 5, strength: 0.6)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 8) {
                    WispMark(size: 22, style: .glyph)
                    Text(Brand.name).wispTitleFont(15)
                    Spacer()
                    Text(rangeText).font(.system(size: 12)).opacity(0.55)
                }
                Spacer(minLength: 18)
                Text("This week, \(Brand.name) blocked").font(.system(size: 15)).opacity(0.7)
                Text(week.blocked.formatted())
                    .font(.system(size: 64, weight: .thin))
                    .monospacedDigit()
                Text(week.blocked == 1 ? "ad or tracker" : "ads and trackers").font(.system(size: 15)).opacity(0.7)
                Spacer(minLength: 18)
                HStack(alignment: .bottom, spacing: 28) {
                    stat("Data saved", "About \(ByteCountFormatter.string(fromByteCount: week.bytesSaved, countStyle: .file))")
                    stat("Waiting saved", week.timeSavedText)
                    if !week.topSites.isEmpty { stat("Most blocked", week.topSites.prefix(2).joined(separator: ", ")) }
                    Spacer()
                    bars
                }
            }
            .padding(28)
        }
        .foregroundStyle(.white)
        .frame(width: Self.size.width, height: Self.size.height)
        .environment(\.colorScheme, .dark)
    }

    private func stat(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.system(size: 11)).opacity(0.5)
            Text(value).font(.system(size: 13, weight: .medium)).lineLimit(1)
        }
    }

    /// Seven thin bars, one per day.
    private var bars: some View {
        let peak = max(week.perDay.max() ?? 0, 1)
        return HStack(alignment: .bottom, spacing: 4) {
            ForEach(Array(week.perDay.enumerated()), id: \.offset) { _, count in
                Capsule()
                    .fill(Color.white.opacity(count == 0 ? 0.15 : 0.75))
                    .frame(width: 5, height: max(4, 40 * CGFloat(count) / CGFloat(peak)))
            }
        }
        .frame(height: 40, alignment: .bottom)
    }

    private var rangeText: String {
        let start = Calendar.current.date(byAdding: .day, value: -6, to: ending) ?? ending
        return "\(start.formatted(.dateTime.month(.abbreviated).day())) – \(ending.formatted(.dateTime.month(.abbreviated).day()))"
    }

    /// The card as an image, at twice its size for sharp sharing.
    @MainActor
    static func image(week: PrivacyWeek, ending: Date) -> NSImage? {
        let renderer = ImageRenderer(content: PrivacyCardView(week: week, ending: ending))
        renderer.scale = 2
        return renderer.nsImage
    }
}

/// Shows the card with Copy, Save and Share.
struct PrivacyCardSheet: View {
    let stats: ShieldsStatsStore
    @Environment(\.wispDismiss) private var dismiss
    @State private var image: NSImage?

    var body: some View {
        let week = stats.stats.week()
        VStack(spacing: 16) {
            PrivacyCardView(week: week, ending: .now)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .shadow(color: .black.opacity(0.18), radius: 14, y: 6)
            Text("Data and time saved are estimates. Private windows aren't counted.")
                .font(.caption)
                .foregroundStyle(.secondary)
            HStack {
                Button("Copy Image") {
                    guard let image else { return }
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.writeObjects([image])
                }
                Button("Save…") { save() }
                if let image {
                    WispShareButton(items: { [image] }) { Label("Share", systemImage: "square.and.arrow.up") }
                }
                Spacer()
                Button("Done") { dismiss() }.buttonStyle(.wispPrimary).keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: PrivacyCardView.size.width + 40)
        .onAppear { image = PrivacyCardView.image(week: week, ending: .now) }
    }

    private func save() {
        guard let image, let tiff = image.tiffRepresentation, let bitmap = NSBitmapImageRep(data: tiff),
              let png = bitmap.representation(using: .png, properties: [:]) else { return }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.png]
        panel.nameFieldStringValue = "\(Brand.name) privacy card.png"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        try? png.write(to: url)
    }
}
