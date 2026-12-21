import BrowserCore
import DesignSystem
import Notes
import SwiftUI

/// Notes for the page's site, the scratchpad, and (when it's on) clipboard history.
struct NotesPanel: View {
    let model: BrowserWindowModel
    let tools: PowerTools
    @State private var tab: Tab = .site

    enum Tab: Hashable { case site, scratchpad, highlights, lectures, clipboard }

    var body: some View {
        if let id = model.studyIfMade?.assignmentID, model.canUseBoards,
           let item = SpaceBoards.planner(model.spaceID).value.assignments.first(where: { $0.id == id }) {
            AssignmentNotes(model: model, file: SpaceBoards.planner(model.spaceID), item: item)
        } else { regularNotes }
    }

    @ViewBuilder private var regularNotes: some View {
        let notes = tools.notes
        VStack(alignment: .leading, spacing: 10) {
            WispSegmentedPicker(selection: $tab, options: [Tab.site, .scratchpad]
                                    + (showsHighlights ? [.highlights] : [])
                                    + (showsLectures ? [.lectures] : []) + (tools.clipboard != nil ? [.clipboard] : [])) {
                switch $0 {
                case .site: "This site"
                case .scratchpad: "Scratchpad"
                case .highlights: "Highlights"
                case .lectures: "Videos"
                case .clipboard: "Copied"
                }
            }
            .accessibilityLabel("Show")
            if let problem = notes.problem {
                Label(problem, systemImage: "exclamationmark.triangle").font(.caption).foregroundStyle(.orange)
            }
            switch tab {
            case .site:
                if let site = model.noteSite {
                    Text(site).font(.caption).foregroundStyle(.secondary)
                    editor(Binding(get: { notes.note(for: site) }, set: { notes.setNote($0, for: site) }),
                           prompt: "Notes for \(site)…")
                    Button("Add Selected Text", systemImage: "text.quote") { model.addSelectionToNote() }
                        .wispHelp(model.settings.shortcuts.hint("Quote what's selected on the page", for: .addSelectionToNote))
                } else {
                    Text("Open a website to keep notes for it.")
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            case .scratchpad:
                editor(Binding(get: { notes.scratchpad }, set: { notes.scratchpad = $0 }), prompt: "Jot something down…")
            case .highlights:
                HighlightsList(model: model, notes: notes)
            case .lectures:
                LectureNotesList(model: model, notes: notes)
            case .clipboard:
                ClipboardList(model: model, tools: tools)
            }
        }
        .padding(12)
        .noteDropTarget(model, scratchpad: tab != .site)
        .onChange(of: tools.clipboard == nil) { _, off in if off, tab == .clipboard { tab = .site } }
        // Deleting the last highlight hides its tab; don't stay on a tab that's gone.
        .onChange(of: showsHighlights) { _, shown in if !shown, tab == .highlights { tab = .site } }
        .onChange(of: model.conveniencesIfMade?.highlightsRequest ?? 0, initial: true) { _, request in
            if request > 0, showsHighlights { tab = .highlights }
        }
    }

    /// Highlights, once you've made some (and the switch is on).
    private var showsHighlights: Bool {
        model.helpers.highlights && !tools.notes.highlightPages.isEmpty
    }

    /// Lecture mode's notes, once there are some.
    private var showsLectures: Bool { model.isEnabled(.lectureMode) && !tools.notes.lectures.isEmpty }

    private func editor(_ text: Binding<String>, prompt: String) -> some View {
        TextEditor(text: text)
            .font(.system(size: 13))
            .scrollContentBackground(.hidden)
            .padding(6)
            .background(RoundedRectangle(cornerRadius: 8).fill(Color.primary.opacity(0.04)))
            .overlay(alignment: .topLeading) {
                if text.wrappedValue.isEmpty {
                    Text(prompt).foregroundStyle(.tertiary).padding(.horizontal, 11).padding(.vertical, 6)
                        .allowsHitTesting(false)
                }
            }
    }
}

/// Text copied in Wisp this session, newest first. Click one to copy it again.
private struct ClipboardList: View {
    let model: BrowserWindowModel
    let tools: PowerTools

    var body: some View {
        if let clipboard = tools.clipboard {
            let items = clipboard.history.items
            if items.isEmpty {
                Text("Text you copy in \(Brand.name) shows up here. It's kept until you quit.")
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 6) {
                        ForEach(items) { item in
                            Button {
                                clipboard.copy(text: item.text)
                                model.showPageToolNote("Copied")
                            } label: {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.text).lineLimit(3).font(.system(size: 12))
                                        .foregroundStyle(item.isLink ? AnyShapeStyle(.tint) : AnyShapeStyle(Color.primary))
                                    Text(item.copied, style: .relative).font(.caption2).foregroundStyle(.tertiary)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(8)
                                .background(RoundedRectangle(cornerRadius: 8).fill(Color.primary.opacity(0.04)))
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .wispHelp("Copy again")
                            .wispContextMenu {
                                Button("Remove") { clipboard.remove(item.id) }
                            }
                        }
                    }
                }
                Button("Clear", role: .destructive) { clipboard.clear() }
                    .buttonStyle(.wispLink)
            }
        }
    }
}
