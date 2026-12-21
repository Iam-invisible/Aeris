import BrowserCore
import DesignSystem
import SwiftUI

/// The options under Audio and picture in picture: floating videos when you switch tabs, and one sound at a time.
struct MediaHelperRows: View {
    let settings: SettingsStore

    var body: some View {
        if settings.settings.isEnabled(.media) {
            WispMenuPicker("Float videos in", selection: settings.binding(\.conveniences.floatingVideo),
                           options: Array(FloatingVideoStyle.allCases)) { $0.displayName }
            Toggle("Float playing videos when you switch tabs", isOn: settings.binding(\.conveniences.autoPictureInPicture))
            Toggle("Pause other tabs when one starts playing", isOn: settings.binding(\.conveniences.oneMediaAtATime))
        }
    }
}

/// Settings ▸ Privacy: what Wisp keeps from your reading and typing, and how to clear it.
struct ReadingPrivacySection: View {
    let settings: SettingsStore
    let library: Library?
    @State private var pageCount: Int?
    @State private var confirmsClear = false

    var body: some View {
        Section {
            Toggle("Put back text you typed after a crash or reload", isOn: settings.binding(\.conveniences.keepTypedText))
            Toggle("Search the words on pages you've read", isOn: settings.binding(\.conveniences.pageTextSearch))
            if let pageCount, pageCount > 0 {
                LabeledContent(pageCount == 1 ? "1 page remembered" : "\(pageCount) pages remembered") {
                    Button("Clear…") { confirmsClear = true }
                        .buttonStyle(.wispLink)
                }
            }
        } header: {
            Text("Your reading and typing")
        } footer: {
            Text("Typed text is encrypted on this Mac and deleted after a day; passwords, card numbers and codes are never kept. Pages you read for 20 seconds can be found by their words in the command bar and History, except in private windows and on sensitive sites like banks and email.")
        }
        .task(id: settings.settings.conveniences.pageTextSearch) { await count() }
        .wispConfirm("Forget the words of pages you've read?", isPresented: $confirmsClear,
                     message: "Your history stays. You can't undo this.", confirm: "Clear", destructive: true) {
            Task {
                try? await library?.database?.clearPageText()
                await count()
            }
        }
        .onChange(of: settings.settings.conveniences.pageTextSearch) { _, on in
            // Turning it off forgets what it kept.
            guard !on else { return }
            Task {
                try? await library?.database?.clearPageText()
                await count()
            }
        }
    }

    private func count() async {
        pageCount = (try? await library?.database?.pageTextCount()) ?? 0
    }
}
