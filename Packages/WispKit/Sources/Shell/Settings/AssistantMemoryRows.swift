import Assistant
import BrowserCore
import DesignSystem
import SwiftUI

/// Everything the assistant remembers about you, under the Assistant's options: each
/// fact with a way to delete it, and Forget Everything. Shown while Memory about you is on, or while anything
/// from before is still kept (so turning it off never hides what's stored).
struct AssistantMemoryRows: View {
    /// Whether to show the section at all, without opening the file when memory was never used.
    static func isVisible(_ settings: SettingsStore) -> Bool {
        guard settings.settings.isEnabled(.assistant) else { return false }
        return settings.settings.assistantMode(.memory) != .off || AssistantMemoryStore.hasSavedMemory
    }

    var body: some View {
        ToolOptionHeading("What the assistant remembers", "Kept only on this Mac. Never health, money, beliefs or contact details, and private windows don't use or add to it. In a chat, say “forget that …” or “what do you know about me”.")
        MemoryList(store: AssistantMemoryStore.shared)
    }
}

private struct MemoryList: View {
    let store: AssistantMemoryStore
    @State private var confirmingForgetAll = false

    var body: some View {
        if let problem = store.problem {
            Label(problem, systemImage: "exclamationmark.circle")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
        if store.facts.isEmpty {
            Text("Nothing yet.")
                .foregroundStyle(.secondary)
        } else {
            ForEach(store.facts.reversed()) { fact in
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(fact.text)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(caption(for: fact))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                    IconButton("trash", help: "Forget this", size: 22) { store.remove(fact.id) }
                }
            }
            Button("Forget everything…", role: .destructive) { confirmingForgetAll = true }
                .wispConfirm("Forget everything the assistant remembers about you?", isPresented: $confirmingForgetAll,
                             message: "This can't be undone.", confirm: "Forget everything", destructive: true) {
                    store.removeAll()
                }
        }
    }

    private func caption(for fact: MemoryFact) -> String {
        let when = fact.added.formatted(.relative(presentation: .named))
        return fact.source == .told ? "You asked it to remember, \(when)" : "Picked up from a chat, \(when)"
    }
}
