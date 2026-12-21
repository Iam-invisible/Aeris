import BrowserCore
import DesignSystem
import SwiftUI

/// Setup ▸ "What are you using Wisp for?": Study, Dev, or both. Picking one makes your first Space that place;
/// picking both adds a second Space for the other. Everything else stays Everyday.
///
/// Why: Wisp shifts with what you're doing (DECISIONS.md "Places"), so the first thing it asks is what that is.
/// Every pick writes straight to settings, like the rest of setup.
struct PlacesStep: View {
    let settings: SettingsStore
    /// Spaces this step added, so unticking removes only those (they have no tabs yet).
    @State private var added: Set<UUID> = []

    var body: some View {
        let spaces = settings.settings.spaces
        let study = spaces.contains { $0.place == .study }
        let dev = spaces.contains { $0.place == .dev }
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                PlaceToggle(place: .study, isOn: study, detail: "Lecture notes, Quiz me, flashcards and study sessions up front.") {
                    toggle(.study, on: !study)
                }
                PlaceToggle(place: .dev, isOn: dev, detail: "Your localhost servers, repos and docs, and the inspector a key away.") {
                    toggle(.dev, on: !dev)
                }
            }
            Text("Everything else lives in Everyday. Change a Space's place from its menu or in Settings ▸ Spaces.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private func toggle(_ place: SpacePlace, on: Bool) {
        withMotion(settings.settings.motion) {
            var created = added
            settings.update { $0.spaces = PlaceSetup.spaces($0.spaces, setting: place, on: on, added: &created) }
            added = created
        }
    }
}

private struct PlaceToggle: View {
    let place: SpacePlace
    let isOn: Bool
    let detail: String
    let action: () -> Void
    @State private var hovering = false
    @Environment(\.colorScheme) private var scheme
    @Environment(\.wispMotion) private var motion

    var body: some View {
        let paper = WispPaper(place: place, spaceColor: .breeze)
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        let ink = Color.primary.opacity(scheme == .dark ? 0.6 : 0.9)
        Button(action: action) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .firstTextBaseline) {
                    Text(place.title).wispTitleFont(20)
                    Spacer()
                    Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 17))
                        .foregroundStyle(isOn ? AnyShapeStyle(ink) : AnyShapeStyle(.tertiary))
                }
                Text(detail)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 4)
                Spacer(minLength: 10)
            }
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: 150, alignment: .topLeading)
            .background {
                ZStack(alignment: .bottom) {
                    paper.sheet(scheme)
                    WispPaperPattern(paper: paper, marginX: 22, firstRule: 92)
                        .mask(LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom))
                }
            }
            .clipShape(shape)
            .overlay { shape.strokeBorder(isOn ? ink : Color.primary.opacity(hovering ? 0.3 : 0.14), lineWidth: isOn ? 1.75 : 1) }
            .background { shape.fill(ink).offset(x: 4, y: 4).opacity(isOn ? 1 : 0) }
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .onHover { inside in withMotion(motion) { hovering = inside } }
        .accessibilityLabel("\(place.title): \(detail)")
        .accessibilityAddTraits(isOn ? [.isSelected, .isButton] : .isButton)
    }
}
