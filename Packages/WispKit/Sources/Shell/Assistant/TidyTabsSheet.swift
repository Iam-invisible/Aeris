import Assistant
import BrowserCore
import DesignSystem
import SwiftUI

/// Spaces ▸ Tidy Tabs: the on-device model groups this Space's loose tabs by topic and names the groups. You can
/// sort them into a folder per group, move a group to a new Space, and archive tabs that look finished.
/// Tabs already in your folders are left alone. Nothing changes until you choose.
struct TidyTabsSheet: View {
    let model: BrowserWindowModel
    @State private var plan: TidyPlan?
    @State private var problem: String?
    @State private var duplicates: [ResearchDuplicates.Match] = []
    @State private var finished: Set<UUID> = []
    @State private var movedGroups: Set<String> = []

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label("Tidy tabs", systemImage: "sparkles").wispTitleFont(15)
            content
            HStack {
                Text("Checks titles and links on this Mac.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Done") { model.showsTidyTabs = false }
                    .keyboardShortcut(.cancelAction)
                if let plan, !plan.groups.isEmpty {
                    Button("Sort into Folders") {
                        model.sortTabsIntoFolders(plan.groups)
                        model.showsTidyTabs = false
                    }
                    .buttonStyle(.wispPrimary)
                    .keyboardShortcut(.defaultAction)
                }
            }
        }
        .padding(20)
        .frame(width: 460)
        .frame(minHeight: 280)
        .task { await makePlan() }
    }

    @ViewBuilder
    private var content: some View {
        if let plan {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if let problem { Text(problem).foregroundStyle(.secondary) }
                    if plan.groups.isEmpty && duplicates.isEmpty && plan.finishedTabIDs.isEmpty && problem == nil {
                        Text("Your tabs already look tidy.").foregroundStyle(.secondary)
                    }
                    ForEach(Array(plan.groups.enumerated()), id: \.element.id) { index, group in
                        groupView(group, index: index)
                    }
                    if !plan.finishedTabIDs.isEmpty || !duplicates.isEmpty { finishedView(plan) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxHeight: 380)
        } else {
            WispThinking("Looking at your tabs…", size: .large)
                .frame(maxWidth: .infinity, minHeight: 160)
        }
    }

    private func groupView(_ group: TidyGroup, index: Int) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                BreezeText(group.name, animatesOnAppear: true, delay: Double(index) * 0.12).font(.headline)
                Text("\(group.tabIDs.count)").foregroundStyle(.secondary)
                Spacer()
                if movedGroups.contains(group.name) {
                    Text("Moved").font(.caption).foregroundStyle(.secondary)
                } else if !model.isPrivate, group.name != TidyPlan.otherGroupName {
                    Button("Move to New Space") {
                        model.moveTabsToNewSpace(group.tabIDs, named: group.name)
                        movedGroups.insert(group.name)
                    }
                    .buttonStyle(.wispLink)
                    .font(.caption)
                }
            }
            ForEach(group.tabIDs, id: \.self) { id in
                if let tab = model.tab(id) {
                    Text(tab.displayTitle).font(.callout).foregroundStyle(.secondary).lineLimit(1).padding(.leading, 8)
                }
            }
        }
    }

    private func finishedView(_ plan: TidyPlan) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Review before closing").font(.headline)
            ForEach(duplicates) { match in
                if let first = model.store.tab(match.original), let copy = model.store.tab(match.id) {
                    Toggle(isOn: Binding(get: { finished.contains(match.id) }, set: { on in
                        if on { finished.insert(match.id) } else { finished.remove(match.id) }
                    })) {
                        VStack(alignment: .leading) {
                            Text(copy.displayTitle).lineLimit(1)
                            Text((match.sameAddress ? "Same link as " : "Similar title to ") + first.displayTitle)
                                .lineLimit(1).font(.caption).foregroundStyle(.secondary)
                        }
                    }.toggleStyle(.wispCheckbox)
                }
            }
            ForEach(plan.finishedTabIDs.filter { id in !duplicates.contains { $0.id == id || $0.original == id } }, id: \.self) { id in
                if let tab = model.tab(id) {
                    Toggle(tab.displayTitle, isOn: Binding(
                        get: { finished.contains(id) },
                        set: { if $0 { finished.insert(id) } else { finished.remove(id) } }))
                        .toggleStyle(.wispCheckbox)
                        .lineLimit(1)
                }
            }
            Button(model.isPrivate ? "Close Selected" : "Archive Selected") {
                let eligible = model.store.regularTabs.filter { $0.folderID == nil && finished.contains($0.id) }
                model.archiveTabs(eligible.map(\.id))
                finished = []
            }
            .disabled(finished.isEmpty)
        }
    }

    private func makePlan() async {
        let empty = TidyPlan(groups: [], finishedTabIDs: [], order: [])
        let loose = model.store.regularTabs.filter { $0.folderID == nil && !model.isProtected($0.url) }
        duplicates = ResearchDuplicates.matches(loose.compactMap { tab in
            tab.url.map { (tab.id, tab.displayTitle, $0) }
        }, selected: model.store.selectedID)
        guard AssistantAvailability.status.isAvailable else {
            plan = empty
            problem = AssistantAvailability.status.message
            return
        }
        // Tabs you've already put in folders stay there.
        let tabs = loose.map {
            TidyInput(id: $0.id, title: $0.displayTitle, host: $0.url?.host() ?? "")
        }
        guard tabs.count > 1 else {
            plan = empty
            problem = model.store.folders.isEmpty ? "Open a few more tabs first." : "Your tabs are already in folders."
            return
        }
        do {
            let made = try await TabTidier.plan(for: tabs)
            plan = made
            finished = []
        } catch {
            plan = empty
            problem = TabTidier.message(for: error)
        }
    }
}

extension BrowserWindowModel {
    /// Sorts this Space's loose tabs into a folder per topic (Tidy Tabs).
    func sortTabsIntoFolders(_ groups: [TidyGroup]) {
        clearTabMultiSelection()
        withMotion(motion) { _ = store.sortIntoFolders(groups) }
        sessionChanged()
    }

    /// Makes a Space with a suggested name and moves the tabs there.
    func moveTabsToNewSpace(_ ids: [UUID], named name: String) {
        guard !isPrivate else { return }
        let current = spaceID
        let space = settings.saveSpace(Space(name: name))
        for id in ids { moveTab(id, toSpace: space.id) }
        // Moving selects each tab in the new Space; stay where you were.
        switchSpace(to: current)
    }

    /// Archives tabs that look finished (private windows close them instead).
    func archiveTabs(_ ids: [UUID]) {
        if isPrivate {
            ids.forEach(close)
            return
        }
        let archived = archive(ids)
        if !archived.isEmpty { tabArchive?.add(archived) }
    }
}
