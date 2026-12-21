import BrowserCore
import Import
import DesignSystem
import SwiftUI

/// Setup ▸ Extensions: ones found in the browser you imported from, plus a few that are known to work well.
struct ExtensionsStep: View {
    @Bindable var model: OnboardingModel

    var body: some View {
        let importer = model.importer
        let found = importer.foundExtensions
        let recommended = RecommendedExtensions.all.filter { pick in
            !found.contains { $0.id == pick.id } && !importer.isInstalled(pick.id)
        }
        VStack(alignment: .leading, spacing: 20) {
            if !found.isEmpty {
                SetupGroup(title: "From \(importer.selectedBrowser?.name ?? "your other browser")") {
                    ForEach(found) { item in row(id: item.id, name: item.name, blurb: nil) }
                }
            }
            if !recommended.isEmpty {
                SetupGroup(title: "Recommended") {
                    ForEach(recommended) { pick in row(id: pick.id, name: pick.name, blurb: pick.blurb) }
                }
            }
            if found.isEmpty && recommended.isEmpty {
                Text("You already have everything we'd suggest.").foregroundStyle(.secondary)
            }
            HStack(spacing: 10) {
                Button("Add from Chrome Web Store…") { add(found: found, recommended: recommended) }
                    .disabled(model.chosenExtensions.isEmpty || isBusy)
                status
            }
            ForEach(importer.extensionProblems, id: \.self) { problem in
                Text(problem).font(.caption).foregroundStyle(.orange)
            }
            Text("Each one is downloaded from the Chrome Web Store and checked, and you'll see what it can access before it's added.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .extensionConfirmation(importer)
    }

    private func row(id: String, name: String, blurb: String?) -> some View {
        Toggle(isOn: Binding(get: { model.chosenExtensions.contains(id) },
                             set: { on in if on { model.chosenExtensions.insert(id) } else { model.chosenExtensions.remove(id) } })) {
            VStack(alignment: .leading, spacing: 1) {
                Text(name)
                if let blurb { Text(blurb).font(.caption).foregroundStyle(.secondary) }
            }
        }
        .toggleStyle(.wispCheckbox)
    }

    private func add(found: [ImportedExtension], recommended: [RecommendedExtension]) {
        let all = found.map { (id: $0.id, name: $0.name) } + recommended.map { (id: $0.id, name: $0.name) }
        model.importer.prepareExtensions(all.filter { model.chosenExtensions.contains($0.id) })
        model.chosenExtensions = []
    }

    private var isBusy: Bool {
        switch model.importer.extensionPhase {
        case .preparing, .installing, .confirming: true
        default: false
        }
    }

    @ViewBuilder
    private var status: some View {
        switch model.importer.extensionPhase {
        case .preparing(let done, let total):
            ProgressView().controlSize(.small)
            Text("Downloading \(done) of \(total)…").font(.caption).foregroundStyle(.secondary)
        case .installing:
            ProgressView().controlSize(.small)
        case .done(let count) where count > 0:
            Label(count == 1 ? "Added 1 extension." : "Added \(count) extensions.", systemImage: "checkmark.circle.fill")
                .font(.caption)
                .foregroundStyle(.green)
        default:
            EmptyView()
        }
    }
}
