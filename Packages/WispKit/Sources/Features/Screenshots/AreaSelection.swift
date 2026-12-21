import AppKit

/// Lets the user drag out a rectangle over a view (crosshair cursor, dimmed outside, size label);
/// Escape or a click without dragging cancels. Removes itself when done, so it costs nothing afterwards.
@MainActor public enum AreaSelection {
    /// The selection in progress, if any. Starting a new one cancels it.
    private static weak var current: AreaSelectionOverlay?

    /// Starts a selection over `view`. `completion` gets the rectangle in `view`'s coordinates with a
    /// top-left origin (ready for `PageCapture.area(_:of:)` when `view` is the web view), or `nil` if cancelled.
    public static func begin(over view: NSView, completion: @escaping @MainActor (CGRect?) -> Void) {
        current?.cancel()
        let overlay = AreaSelectionOverlay(target: view, completion: completion)
        current = overlay
        overlay.install()
    }
}
