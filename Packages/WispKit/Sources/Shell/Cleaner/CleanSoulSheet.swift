import BrowserCore
import DesignSystem
import SwiftUI

/// History ▸ Clean your soul: keep your history, but take out the sites you'd rather not see in it, and (by default)
/// put wholesome pages where they were. Your picks are remembered, so next time it's one click.
struct CleanSoulSheet: View {
    let library: Library
    let settings: SettingsStore
    @State private var candidates: [SoulCandidate] = []
    @State private var typed = ""
    @State private var isLoading = true
    @State private var isCleaning = false
    @State private var done: Int?
    @Environment(\.wispDismiss) private var dismiss

    private var picks: CleanupSettings { settings.settings.cleanup }
    private var picked: [SoulCandidate] { candidates.filter(\.isPicked) }
    private var pickedVisits: Int { picked.reduce(0) { $0 + $1.visits } }

    var body: some View {
        WispDialog("Clean your soul", message: message, width: 440) {
            Image(systemName: "sparkles")
                .font(.system(size: 18, weight: .medium))
                .foregroundStyle(WispPalette.ink)
                .frame(width: 34, height: 34)
                .background(Circle().fill(Color.primary.opacity(0.06)))
        } content: {
            VStack(alignment: .leading, spacing: 10) {
                if let done {
                    Text(done == 0 ? "Nothing to clean: those sites aren't in your history."
                         : done == 1 ? "1 page cleaned out." : "\(done) pages cleaned out.")
                        .font(.wispTagline(14))
                } else if isLoading {
                    HStack(spacing: 8) {
                        WispSpinner().controlSize(.small)
                        Text("Reading your history…").font(.callout).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, minHeight: 120)
                } else {
                    siteList
                    HStack(spacing: 8) {
                        TextField("Add a site, like youtube.com", text: $typed)
                            .wispField()
                            .onSubmit(addTyped)
                        Button("Add", action: addTyped)
                            .disabled(SoulSites.site(fromTyped: typed) == nil)
                    }
                    WispDivider()
                    Toggle(isOn: Binding(get: { picks.soulSwapsInWholesome },
                                         set: { on in settings.update { $0.cleanup.soulSwapsInWholesome = on } })) {
                        Text("Swap in wholesome pages")
                        Text("Wikipedia, Khan Academy, NASA and more, at the same times. Off: just forget them")
                    }
                    Toggle(isOn: Binding(get: { picks.cleansSoul },
                                         set: { on in settings.update { $0.cleanup.cleansSoul = on } })) {
                        Text("Also when clearing history")
                        Text("Clear History and Clean up fill the gap with wholesome pages too")
                    }
                }
            }
            .toggleStyle(.wisp)
        } actions: {
            if done != nil {
                Button("Done") { dismiss() }
                    .buttonStyle(.wispPrimary)
                    .keyboardShortcut(.defaultAction)
            } else {
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button(isCleaning ? "Cleaning…" : "Clean your soul") { Task { await clean() } }
                    .buttonStyle(.wispPrimary)
                    .disabled(picked.isEmpty || isCleaning)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .task { await load() }
    }

    private var message: String {
        if done != nil {
            return picks.soulSwapsInWholesome ? "Wholesome pages are where they were." : "They're gone from your history."
        }
        guard !picked.isEmpty else { return "Tick the sites you'd rather not see in your history. The rest stays." }
        let visits = pickedVisits == 1 ? "1 visit" : "\(pickedVisits.formatted()) visits"
        let sites = picked.count == 1 ? "1 site" : "\(picked.count) sites"
        return picks.soulSwapsInWholesome
            ? "\(visits) to \(sites) will be swapped for wholesome pages. The rest of your history stays."
            : "\(visits) to \(sites) will be forgotten. The rest of your history stays."
    }

    private var siteList: some View {
        ScrollView {
            VStack(spacing: 0) {
                ForEach(candidates) { candidate in
                    SoulSiteRow(candidate: candidate) { toggle(candidate.site) }
                    if candidate.id != candidates.last?.id { WispDivider().padding(.leading, 36) }
                }
            }
        }
        .frame(height: min(CGFloat(max(candidates.count, 1)) * 33, 232))
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.primary.opacity(0.035)))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.primary.opacity(0.07)))
        .overlay {
            if candidates.isEmpty {
                Text("Your history is empty.").font(.callout).foregroundStyle(.secondary)
            }
        }
    }

    private func load() async {
        let remembered = picks.soulSites
        let hosts = await library.busiestHosts(limit: 60)
        let counts = await library.visitCounts(onSites: remembered)
        candidates = SoulSites.candidates(hosts: hosts, remembered: remembered, counts: counts)
        isLoading = false
    }

    private func toggle(_ site: String) {
        guard let index = candidates.firstIndex(where: { $0.site == site }) else { return }
        candidates[index].isPicked.toggle()
    }

    private func addTyped() {
        guard let site = SoulSites.site(fromTyped: typed) else { return }
        typed = ""
        if let index = candidates.firstIndex(where: { $0.site == site }) {
            candidates[index].isPicked = true
            return
        }
        Task {
            let visits = await library.visitCounts(onSites: [site])[site] ?? 0
            candidates.insert(SoulCandidate(site: site, visits: visits, isTimeSink: SoulSites.timeSinks.contains(site),
                                            isPicked: true), at: 0)
        }
    }

    private func clean() async {
        let sites = picked.map(\.site)
        isCleaning = true
        settings.update { $0.cleanup.soulSites = sites }
        done = await library.cleanSoul(sites: sites, swap: picks.soulSwapsInWholesome)
        isCleaning = false
    }
}

/// One site to tick, with its visits and a quiet "time sink" hint.
private struct SoulSiteRow: View {
    let candidate: SoulCandidate
    let toggle: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: toggle) {
            HStack(spacing: 10) {
                WispCheckbox(isOn: candidate.isPicked, hovering: hovering)
                Text(candidate.site).font(.system(size: 12.5, weight: .medium)).lineLimit(1)
                if candidate.isTimeSink {
                    Text("time sink")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(Capsule().fill(Color.primary.opacity(0.06)))
                }
                Spacer(minLength: 8)
                Text(candidate.visits == 1 ? "1 visit" : "\(candidate.visits.formatted()) visits")
                    .font(.system(size: 11.5))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 12)
            .frame(height: 32)
            .contentShape(Rectangle())
            .background(Color.primary.opacity(hovering ? 0.03 : 0))
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(candidate.isPicked ? [.isSelected] : [])
    }
}
