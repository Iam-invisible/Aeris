import BrowserCore
import DesignSystem
import PDFKit
import SwiftUI

@MainActor @Observable
final class PaperPair {
    var first: StudyPaper?
    var second: StudyPaper?
    var split = false

    func prepare() {
        if first == nil { first = StudyPaper() }
        if split, second == nil { second = StudyPaper() }
    }
}

struct PDFWorkstation: View {
    let papers: PaperPair
    let ocrEnabled: Bool

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                Text("Save a copy before closing this window. Scanned text is searchable here and isn’t exported.")
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                Spacer()
                Button(papers.split ? "Single view" : "Side by side") { papers.split.toggle(); papers.prepare() }
                    .fixedSize()
            }.padding(.horizontal, 14)
            HStack(spacing: 6) {
                if let first = papers.first { PaperPane(paper: first, other: papers.second, ocrEnabled: ocrEnabled) }
                if papers.split, let second = papers.second {
                    Divider()
                    PaperPane(paper: second, other: papers.first, ocrEnabled: ocrEnabled)
                }
            }
        }.padding(.vertical, 12)
            .onAppear { papers.prepare() }
            .onChange(of: ocrEnabled) { _, on in if !on { papers.first?.cancel(); papers.second?.cancel() } }
    }
}

private struct PaperPane: View {
    let paper: StudyPaper
    let other: StudyPaper?
    let ocrEnabled: Bool
    @State private var query = ""
    @State private var replacing = false
    @State private var closing = false

    var body: some View {
        VStack(spacing: 8) {
            if paper.loaded {
                HStack {
                    Text((paper.dirty ? "• " : "") + paper.name).font(.headline).lineLimit(1).truncationMode(.middle)
                    Spacer()
                    Button("Open…") { closing = false; if paper.dirty { replacing = true } else { paper.choose() } }
                    Button("Save copy…") { paper.saveCopy(protecting: other?.address) }
                    icon("xmark", "Close document") {
                        closing = true
                        if paper.dirty { replacing = true } else { paper.close() }
                    }
                }
                HStack(spacing: 6) {
                    icon("highlighter", "Highlight selection") { paper.highlight() }
                    icon(paper.pen ? "pencil.circle.fill" : "pencil", paper.pen ? "Stop drawing" : "Draw") { paper.togglePen() }
                    icon("arrow.uturn.backward", "Undo annotation") { paper.undo() }.disabled(paper.changes.isEmpty)
                    Menu {
                        Button("Bookmark this page") { paper.bookmark() }
                        Divider()
                        ForEach(paper.bookmarks) { mark in
                            Button(mark.title) { paper.view.go(to: mark.page) }
                        }
                    } label: { Image(systemName: "bookmark") }
                    .fixedSize().accessibilityLabel("Bookmarks").wispHelp("Bookmarks")
                    Spacer()
                    icon("minus.magnifyingglass", "Zoom out") { paper.view.zoomOut(nil) }
                    icon("plus.magnifyingglass", "Zoom in") { paper.view.zoomIn(nil) }
                    if ocrEnabled {
                        if paper.scanning {
                            Button("Stop") { paper.cancel() }
                        } else {
                            Menu("Scan text") {
                                Button("Printed text") { paper.scan() }
                                Button("Handwriting and print") { paper.scan(handwriting: true) }
                            }.fixedSize().wispHelp("Recognize printed and handwritten words on this Mac")
                        }
                    }
                }
                HStack {
                    TextField("Search pages and handwriting", text: $query).onSubmit { paper.find(query) }
                    Button("Next") { paper.find(query) }.disabled(paper.scanning || query.isEmpty)
                }
                if !paper.status.isEmpty { Text(paper.status).font(.caption).lineLimit(3).textSelection(.enabled) }
                PDFHost(paper: paper)
            } else {
                Spacer()
                Image(systemName: "doc.richtext").font(.system(size: 36)).foregroundStyle(.secondary)
                Button("Open PDF or image…") { paper.choose() }.buttonStyle(.wispPrimary)
                Text(paper.status).font(.callout).foregroundStyle(.secondary)
                Spacer()
            }
        }.padding(.horizontal, 10).controlSize(.small).frame(maxWidth: .infinity, maxHeight: .infinity)
        .onChange(of: paper.address) { _, _ in query = "" }
        .wispConfirm(closing ? "Close this document?" : "Replace this document?", isPresented: $replacing,
                     message: "Unsaved annotations and bookmarks will be lost.",
                     confirm: closing ? "Discard changes" : "Choose file", destructive: true) {
            if closing { paper.close() } else { paper.choose() }
        }
    }

    private func icon(_ name: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: name) }.accessibilityLabel(label).wispHelp(label)
    }
}

private struct PDFHost: NSViewRepresentable {
    let paper: StudyPaper
    func makeNSView(context: Context) -> PDFView { paper.view }
    func updateNSView(_ nsView: PDFView, context: Context) {}
}
