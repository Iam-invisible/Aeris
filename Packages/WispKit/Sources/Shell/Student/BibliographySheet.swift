import AppKit
import BrowserCore
import DesignSystem
import SwiftUI

/// Keep the formatter's italics and hanging indent on export and provide plain text for other apps.
struct BibliographySheet: View {
    let assignment: StudentAssignment
    @State var style: CitationStyle
    @State private var status = ""
    @Environment(\.wispDismiss) private var dismiss
    private var heading: String { style == .apa ? "References" : style == .mla ? "Works Cited" : "Bibliography" }

    var body: some View {
        let citations = assignment.bibliography(style)
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(heading).wispTitleFont(18)
                Spacer()
                WispSegmentedPicker(selection: $style, options: CitationStyle.allCases) { $0.displayName }
                    .frame(width: 224).accessibilityLabel("Citation style")
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(citations.indices, id: \.self) { i in
                        Text(citations[i].plain).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                    }
                }.frame(maxWidth: .infinity, alignment: .leading)
            }.frame(height: 272)
            Text("Check authors and dates in each reading’s Edit citation menu. Copy and Save include italics and hanging indents.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            HStack {
                Text(status).font(.caption)
                Spacer()
                Button("Copy") {
                    let board = NSPasteboard.general
                    board.clearContents()
                    board.declareTypes([.html, .string], owner: nil)
                    board.setString(html(citations), forType: .html)
                    board.setString(([heading] + citations.map(\.plain)).joined(separator: "\n\n"), forType: .string)
                    status = "Copied"
                }
                Button("Save…") {
                    let panel = NSSavePanel()
                    panel.nameFieldStringValue = "\(heading).html"
                    guard panel.runModal() == .OK, let url = panel.url else { return }
                    do { try html(citations).write(to: url, atomically: true, encoding: .utf8); status = "Saved" }
                    catch { status = "Couldn’t save" }
                }
                Button("Done") { dismiss() }.buttonStyle(.wispPrimary).keyboardShortcut(.defaultAction)
            }
        }.padding(20).frame(width: 500).onChange(of: style) { _, _ in status = "" }
    }

    private func html(_ entries: [CitationText]) -> String {
        let rows = entries.map { "<p style='margin:0 0 0 0.5in;text-indent:-0.5in;line-height:2'>\($0.html)</p>" }
        return "<!doctype html><meta charset='utf-8'><h2 style='text-align:center'>\(heading)</h2>" + rows.joined()
    }
}

struct CitationEditor: View {
    @State var reading: BinderReading
    let save: (CitationSource) -> Void
    @State private var authors = ""
    @State private var date = ""
    @State private var site = ""
    @Environment(\.wispDismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Edit citation").wispTitleFont(17)
            TextField("Title", text: $reading.source.title)
            TextField("Website", text: $site)
            TextField("Authors, one per line", text: $authors, axis: .vertical).lineLimit(2...5)
            TextField("Published (YYYY-MM-DD or year)", text: $date)
            Text(reading.source.url.absoluteString).font(.caption).foregroundStyle(.secondary).lineLimit(2)
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                Button("Save") {
                    reading.source.authors = authors.components(separatedBy: .newlines).compactMap(PersonName.parse)
                    reading.source.published = CitationDate.parse(date)
                    reading.source.siteName = site
                    save(reading.source)
                }.buttonStyle(.wispPrimary).keyboardShortcut(.defaultAction)
                    .disabled(reading.source.title.isEmpty || (!date.isEmpty && CitationDate.parse(date) == nil))
            }
        }.padding(20).frame(width: 420)
        .onAppear {
            site = reading.source.siteName ?? ""
            authors = reading.source.authors.map { $0.given.isEmpty ? $0.family : "\($0.family), \($0.given)" }.joined(separator: "\n")
            if let d = reading.source.published {
                date = [d.year, d.month, d.day].compactMap { $0 }.map { String($0) }.joined(separator: "-")
            }
        }
    }
}
