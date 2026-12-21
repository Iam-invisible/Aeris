import CoreGraphics
import Observation

/// The state of one annotation window: the capture, its marks with undo history, and the current tool and
/// color. The toolbar observes it; the canvas redraws through `onChange`.
@MainActor
@Observable
final class AnnotationDocument {
    let image: CGImage
    let suggestedName: String
    private(set) var history = AnnotationHistory()
    var tool: AnnotationTool = .pen {
        didSet { onChange?() }
    }
    var color: AnnotationColor = .red
    /// A short confirmation ("Copied to clipboard") shown at the bottom of the window.
    var notice: String?

    /// Called after anything the canvas draws has changed.
    @ObservationIgnored var onChange: (() -> Void)?

    init(image: CGImage, suggestedName: String) {
        self.image = image
        self.suggestedName = suggestedName
    }

    var annotations: [Annotation] { history.annotations }

    func add(_ annotation: Annotation) {
        guard annotation.isMeaningful else { return }
        history.add(annotation)
        onChange?()
    }

    func undo() {
        history.undo()
        onChange?()
    }

    func redo() {
        history.redo()
        onChange?()
    }

    /// The capture with its marks, at full resolution.
    func rendered() -> CGImage? {
        AnnotationRenderer.render(image, annotations: history.annotations)
    }
}
