import CoreGraphics

/// The frame for a window an extension opens or resizes (`chrome.windows.create` / `update`). WebKit marks
/// each value the extension left out as NaN, and AppKit throws on a frame with NaN or infinite values,
/// which aborts the app. So every missing value falls back to the window's current one, and the size never
/// goes below a usable minimum.
public enum ExtensionWindowFrame {
    public static let minimumSize = CGSize(width: 200, height: 150)

    /// - Returns: the frame to use, or nil when the extension asked for nothing usable (leave it as is).
    public static func resolve(_ requested: CGRect, current: CGRect) -> CGRect? {
        // A zero size counts as left out too (`CGRect.null` is infinite origin, zero size).
        let x = given(requested.origin.x), y = given(requested.origin.y)
        let width = given(requested.size.width, zeroIsMissing: true)
        let height = given(requested.size.height, zeroIsMissing: true)
        guard x != nil || y != nil || width != nil || height != nil else { return nil }
        let base = current.isNull || !current.isFinite ? CGRect(x: 0, y: 0, width: 1024, height: 768) : current
        let frame = CGRect(x: x ?? base.origin.x, y: y ?? base.origin.y,
                           width: max(width ?? base.width, minimumSize.width),
                           height: max(height ?? base.height, minimumSize.height))
        return frame == current ? nil : frame
    }

    private static func given(_ value: CGFloat, zeroIsMissing: Bool = false) -> CGFloat? {
        guard value.isFinite, !(zeroIsMissing && value == 0) else { return nil }
        return value
    }
}

private extension CGRect {
    var isFinite: Bool {
        origin.x.isFinite && origin.y.isFinite && size.width.isFinite && size.height.isFinite
    }
}
