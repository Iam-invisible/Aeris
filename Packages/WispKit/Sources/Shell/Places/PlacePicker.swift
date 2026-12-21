import BrowserCore
import DesignSystem
import SwiftUI

/// "What's this Space for?": Study, Dev or Everyday, each shown on its own paper. Used in the Space editor and
/// in setup.
///
/// Why: a place is the one choice that changes how a Space looks and what Wisp suggests there, so it's picked
/// by seeing the paper, not from a menu of words.
struct PlacePicker: View {
    @Binding var place: SpacePlace
    var compact = false

    var body: some View {
        HStack(spacing: 8) {
            ForEach(SpacePlace.allCases) { option in
                PlaceOption(place: option, isSelected: place == option, compact: compact) { place = option }
            }
        }
    }
}

private struct PlaceOption: View {
    let place: SpacePlace
    let isSelected: Bool
    let compact: Bool
    let select: () -> Void
    @State private var hovering = false
    @Environment(\.colorScheme) private var scheme
    @Environment(\.wispMotion) private var motion

    var body: some View {
        let paper = WispPaper(place: place, spaceColor: .breeze)
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        let ink = Color.primary.opacity(scheme == .dark ? 0.6 : 0.9)
        Button(action: select) {
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(place.title)
                        .wispTitleFont(compact ? 13 : 16)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                    if !compact {
                        Text(place.blurb)
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                ZStack {
                    paper.sheet(scheme)
                    WispPaperPattern(paper: paper, marginX: 14, firstRule: 10)
                    // A dab of the place's highlighter.
                    WispHighlighterShape()
                        .fill(paper.highlighter.opacity(scheme == .dark ? 0.4 : 0.8))
                        .frame(width: 44, height: 14)
                        .offset(x: -12, y: 2)
                }
                .frame(height: compact ? 26 : 40)
                .clipped()
            }
            .background(paper.desk(scheme))
            .clipShape(shape)
            .overlay { shape.strokeBorder(isSelected ? ink : Color.primary.opacity(hovering ? 0.3 : 0.14),
                                          lineWidth: isSelected ? 1.75 : 1) }
            .background { shape.fill(ink).offset(x: 3, y: 3).opacity(isSelected ? 1 : 0) }
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .onHover { inside in withMotion(motion) { hovering = inside } }
        .accessibilityLabel("\(place.title): \(place.blurb)")
        .accessibilityAddTraits(isSelected ? [.isSelected, .isButton] : .isButton)
    }
}
