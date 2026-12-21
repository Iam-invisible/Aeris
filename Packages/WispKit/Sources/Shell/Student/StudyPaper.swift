import AppKit
import LiveText
import Observation
import PDFKit
import UniformTypeIdentifiers

/// One independently scrollable document with undo for this session. Source files are never written to.
@MainActor @Observable
final class StudyPaper {
    @ObservationIgnored let view = StudyPDFView()
    private(set) var name = ""
    private(set) var address: URL?
    private(set) var changes: [[(PDFPage, PDFAnnotation)]] = []
    private(set) var dirty = false
    private(set) var status = ""
    private(set) var scanning = false
    private(set) var pen = false
    private(set) var loaded = false
    struct Bookmark: Identifiable {
        let id = UUID()
        let title: String
        let page: PDFPage
    }
    private(set) var bookmarks: [Bookmark] = []
    @ObservationIgnored private var recognized: [Int: String] = [:]
    @ObservationIgnored private var job: Task<Void, Never>?
    @ObservationIgnored private var generation = UUID()
    private var query = ""
    private var matches: [Int] = []
    private var selected = -1

    init() {
        view.autoScales = true
        view.displayMode = .singlePageContinuous
        view.strokeFinished = { [weak self] page, annotation in self?.record([(page, annotation)]) }
    }

    func choose() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.pdf, .png, .jpeg, .heic, .tiff]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        load(url)
    }

    func load(_ url: URL) {
        let document: PDFDocument
        if url.pathExtension.lowercased() == "pdf", let pdf = PDFDocument(url: url) {
            document = pdf
        } else if let image = NSImage(contentsOf: url), let page = PDFPage(image: image) {
            document = PDFDocument()
            document.insert(page, at: 0)
        } else { status = "Couldn’t open that file."; return }
        guard !document.isLocked, document.pageCount > 0 else { status = "Choose an unlocked document with pages."; return }
        close()
        name = url.lastPathComponent
        address = url
        view.document = document
        if let root = document.outlineRoot {
            for i in 0..<root.numberOfChildren {
                guard let entry = root.child(at: i), let page = entry.destination?.page else { continue }
                bookmarks.append(Bookmark(title: entry.label ?? "Page \(document.index(for: page) + 1)", page: page))
            }
        }
        view.autoScales = true
        loaded = true
    }

    func close() {
        cancel()
        name = ""
        address = nil
        recognized = [:]
        changes = []
        dirty = false
        status = ""
        query = ""
        matches = []
        selected = -1
        pen = false
        view.drawing = false
        view.document = nil
        bookmarks = []
        loaded = false
    }

    func bookmark() {
        guard let doc = view.document, let page = view.currentPage else { return }
        guard doc.allowsDocumentChanges, doc.allowsDocumentAssembly else { status = "Bookmarks are disabled for this file."; return }
        let title = "Page \(doc.index(for: page) + 1)"
        guard !bookmarks.contains(where: { $0.page === page && $0.title == title }) else {
            status = "This page is already bookmarked."
            return
        }
        let root = doc.outlineRoot ?? PDFOutline()
        let entry = PDFOutline()
        let rect = page.bounds(for: .cropBox)
        entry.label = title
        entry.destination = PDFDestination(page: page, at: CGPoint(x: rect.minX, y: rect.maxY))
        root.insertChild(entry, at: root.numberOfChildren)
        doc.outlineRoot = root
        // PDFKit's incremental writer drops added outlines on file-backed PDFs.
        // A balanced page edit forces a full export without changing any original page.
        let end = doc.pageCount
        doc.insert(PDFPage(), at: end)
        if doc.pageCount == end + 1 { doc.removePage(at: end) }
        bookmarks.append(Bookmark(title: title, page: page))
        status = "Bookmarked page \(doc.index(for: page) + 1)."
        dirty = true
    }

    func togglePen() {
        guard view.document?.allowsCommenting == true else { status = "Annotations are disabled for this file."; return }
        pen.toggle()
        view.drawing = pen
        status = pen ? "Drag to write on the page." : ""
    }

    func highlight() {
        guard view.document?.allowsCommenting == true else { status = "Annotations are disabled for this file."; return }
        guard let selection = view.currentSelection else { status = "Select some text first."; return }
        var group: [(PDFPage, PDFAnnotation)] = []
        for line in selection.selectionsByLine() {
            for page in line.pages {
                let rect = line.bounds(for: page)
                guard !rect.isEmpty else { continue }
                let mark = PDFAnnotation(bounds: rect, forType: .highlight, withProperties: nil)
                mark.color = NSColor.systemYellow.withAlphaComponent(0.55)
                page.addAnnotation(mark)
                group.append((page, mark))
            }
        }
        if !group.isEmpty { view.clearSelection(); record(group) }
    }

    private func record(_ marks: [(PDFPage, PDFAnnotation)]) {
        changes.append(marks)
        dirty = true
        query = ""
        status = ""
    }

    func undo() {
        guard let group = changes.popLast() else { return }
        for (page, mark) in group { page.removeAnnotation(mark) }
        dirty = true
        query = ""
    }

    func saveCopy(protecting other: URL?) {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.pdf]
        panel.nameFieldStringValue = (name as NSString).deletingPathExtension + " annotated.pdf"
        guard panel.runModal() == .OK, let target = panel.url else { return }
        write(to: target, protecting: other)
    }

    func write(to target: URL, protecting other: URL?) {
        guard let doc = view.document else { return }
        guard ![address, other].compactMap({ $0 }).contains(where: {
            $0.resolvingSymlinksInPath() == target.resolvingSymlinksInPath()
        }) else { status = "Choose a new filename to keep your original."; return }
        guard doc.write(to: target) else { status = "Couldn’t save a copy."; return }
        status = "Saved \(target.lastPathComponent)"
        dirty = false
    }

    func cancel() {
        generation = UUID()
        job?.cancel()
        job = nil
        if scanning { status = "Recognition stopped." }
        scanning = false
    }

    func scan(handwriting: Bool = false) {
        guard let doc = view.document, !scanning else { return }
        guard doc.allowsCopying else { status = "Copying is disabled for this file."; return }
        scanning = true
        let token = generation
        job = Task { [weak self] in
            var missed = 0
            var failed = 0
            var accurate = handwriting
            for i in 0..<doc.pageCount {
                guard let self, !Task.isCancelled, self.generation == token else { return }
                self.status = "Recognizing page \(i + 1) of \(doc.pageCount)…"
                guard let page = doc.page(at: i), let image = Self.render(page) else { failed += 1; continue }
                var text = try? await PaperRecognition.read(image, handwriting: accurate)
                if text == nil, accurate, !Task.isCancelled {
                    accurate = false
                    text = try? await PaperRecognition.read(image, handwriting: false)
                }
                guard !Task.isCancelled, self.generation == token else { return }
                guard let text else { failed += 1; continue }
                if text.isEmpty { missed += 1; continue }
                self.recognized[i] = text
                self.query = ""
            }
            guard let self, self.generation == token else { return }
            self.status = "Text found on \(doc.pageCount - missed - failed) of \(doc.pageCount) pages."
            if handwriting && !accurate { self.status += " Handwriting unavailable. Used printed text recognition." }
            if failed > 0 { self.status += " Couldn’t scan \(failed) pages." }
            self.scanning = false
            self.job = nil
        }
    }

    private static func render(_ page: PDFPage) -> CGImage? {
        autoreleasepool {
            let size = page.bounds(for: .cropBox).size
            guard size.width > 0, size.height > 0 else { return nil }
            let ratio = 1800 / max(size.width, size.height)
            let bitmap = page.thumbnail(of: CGSize(width: size.width * ratio, height: size.height * ratio), for: .cropBox)
            return bitmap.cgImage(forProposedRect: nil, context: nil, hints: nil)
        }
    }

    func find(_ raw: String) {
        guard let doc = view.document, !scanning else { return }
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        if query != text {
            query = text
            selected = -1
            matches = (0..<doc.pageCount).filter { i in
                recognized[i]?.localizedCaseInsensitiveContains(text) == true ||
                doc.page(at: i)?.string?.localizedCaseInsensitiveContains(text) == true
            }
        }
        guard !matches.isEmpty else { status = "No matches. Try Scan text for handwritten pages."; return }
        selected = (selected + 1) % matches.count
        let index = matches[selected]
        guard let page = doc.page(at: index) else { return }
        view.go(to: page)
        view.clearSelection()
        if let string = page.string {
            let range = (string as NSString).range(of: text, options: .caseInsensitive)
            if range.location != NSNotFound, let selection = page.selection(for: range) {
                view.setCurrentSelection(selection, animate: false)
                view.scrollSelectionToVisible(nil)
            }
        }
        let snippet = recognized[index]?.components(separatedBy: .newlines).first { $0.localizedCaseInsensitiveContains(text) }
        status = "Page \(index + 1) · \(selected + 1) of \(matches.count)" + (snippet.map { " · \($0)" } ?? "")
    }
}

/// PDFKit wants ink in the annotation's own coordinates. Keep a stroke on the page where it began.
@MainActor
final class StudyPDFView: PDFView {
    var drawing = false
    var strokeFinished: ((PDFPage, PDFAnnotation) -> Void)?
    private var stroke: (page: PDFPage, mark: PDFAnnotation, path: NSBezierPath)?

    override func hitTest(_ point: NSPoint) -> NSView? {
        let hit = super.hitTest(point)
        guard drawing, hit != nil, page(for: convert(point, from: superview), nearest: false) != nil else { return hit }
        return self
    }

    override func mouseDown(with event: NSEvent) {
        guard drawing else { super.mouseDown(with: event); return }
        let point = convert(event.locationInWindow, from: nil)
        guard let page = page(for: point, nearest: false), document?.allowsCommenting == true else { return }
        let rect = page.bounds(for: .cropBox)
        let mark = PDFAnnotation(bounds: rect, forType: .ink, withProperties: nil)
        mark.color = .systemBlue
        let border = PDFBorder()
        border.lineWidth = 2
        mark.border = border
        let path = NSBezierPath()
        let start = convert(point, to: page)
        path.move(to: NSPoint(x: start.x - rect.minX, y: start.y - rect.minY))
        stroke = (page, mark, path)
    }

    override func mouseDragged(with event: NSEvent) {
        guard drawing else { super.mouseDragged(with: event); return }
        guard let (page, mark, path) = stroke else { return }
        let point = convert(convert(event.locationInWindow, from: nil), to: page)
        guard mark.bounds.contains(point) else { return }
        if mark.page != nil { page.removeAnnotation(mark); mark.paths?.forEach { mark.remove($0) } }
        path.line(to: NSPoint(x: point.x - mark.bounds.minX, y: point.y - mark.bounds.minY))
        mark.add(path)
        page.addAnnotation(mark)
    }

    override func mouseUp(with event: NSEvent) {
        guard drawing else { super.mouseUp(with: event); return }
        if let stroke, stroke.mark.page != nil { strokeFinished?(stroke.page, stroke.mark) }
        stroke = nil
    }
}
