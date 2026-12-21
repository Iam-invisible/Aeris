/// The list of marks plus undo and redo. It stores whole snapshots of the list: captures rarely have more
/// than a few dozen marks, so this is cheap and makes every edit (add, remove, clear) undoable the same way.
public struct AnnotationHistory: Equatable, Sendable {
    public private(set) var annotations: [Annotation] = []
    private var undoStack: [[Annotation]] = []
    private var redoStack: [[Annotation]] = []

    public init(annotations: [Annotation] = []) {
        self.annotations = annotations
    }

    public var canUndo: Bool { !undoStack.isEmpty }
    public var canRedo: Bool { !redoStack.isEmpty }

    /// Adds a mark. Anything that was undone can no longer be redone.
    public mutating func add(_ annotation: Annotation) {
        apply(annotations + [annotation])
    }

    /// Removes every mark (undoable).
    public mutating func removeAll() {
        guard !annotations.isEmpty else { return }
        apply([])
    }

    public mutating func undo() {
        guard let previous = undoStack.popLast() else { return }
        redoStack.append(annotations)
        annotations = previous
    }

    public mutating func redo() {
        guard let next = redoStack.popLast() else { return }
        undoStack.append(annotations)
        annotations = next
    }

    private mutating func apply(_ new: [Annotation]) {
        undoStack.append(annotations)
        redoStack.removeAll()
        annotations = new
    }
}
