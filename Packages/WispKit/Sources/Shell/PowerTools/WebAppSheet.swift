import BrowserCore
import DesignSystem
import SwiftUI

/// "Make Web App": the icon, an editable name, and where the app will go.
struct WebAppSheet: View {
    let model: BrowserWindowModel
    let draft: WebAppDraft

    var body: some View {
        VStack(spacing: 16) {
            Group {
                if let icon = draft.icon {
                    Image(decorative: icon, scale: 1).resizable()
                } else {
                    ProgressView().controlSize(.small)
                }
            }
            .frame(width: 96, height: 96)
            Text("Make a web app").wispTitleFont(15)
            Text("\(draft.url.host() ?? "This site") gets its own window and Dock icon. It keeps its own sign-ins, so you'll sign in once in the app.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            TextField("Name", text: Binding(get: { model.webAppDraft?.name ?? draft.name },
                                            set: { model.webAppDraft?.name = $0 }))
                .wispField()
            Text("It goes in ~/Applications/\(Brand.name) Apps, so Spotlight and Launchpad find it.")
                .font(.caption)
                .foregroundStyle(.secondary)
            if let problem = draft.problem {
                Label(problem, systemImage: "exclamationmark.triangle").font(.caption).foregroundStyle(.orange)
            }
            HStack {
                Spacer()
                Button("Cancel") { model.webAppDraft = nil }.keyboardShortcut(.cancelAction)
                Button(draft.isCreating ? "Making…" : "Make App") { model.createWebApp() }
                    .buttonStyle(.wispPrimary)
                    .keyboardShortcut(.defaultAction)
                    .disabled(draft.isCreating || draft.name.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .padding(20)
        .frame(width: 380)
    }
}
