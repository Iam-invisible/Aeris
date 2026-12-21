import CoreGraphics
import Foundation

/// Where a floated video plays: Wisp's own video window, or macOS's picture in picture.
///
/// Why both: macOS's window is the lightest (only the video moves) but looks like every other app and hides the
/// site's own controls and captions. Wisp's window moves the whole tab's page into a small floating window, so the
/// site's controls, captions and quality menu still work, at the cost of keeping the page alive while it floats.
public enum FloatingVideoStyle: String, Codable, CaseIterable, Sendable, Identifiable {
    case wisp, macOS

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .wisp: "\(Brand.name)'s video window"
        case .macOS: "macOS picture in picture"
        }
    }
}

/// Where Wisp's video window opens and how big: the video's shape, about a quarter of the screen wide, in the
/// screen's bottom-right corner. Pure geometry, so it's tested without a screen.
public enum VideoWindowLayout {
    /// Gap between the window and the screen's edges.
    public static let margin: CGFloat = 20
    public static let minWidth: CGFloat = 240
    public static let maxWidth: CGFloat = 640
    /// Used when the video hasn't said its size yet.
    public static let defaultAspect = CGSize(width: 16, height: 9)

    /// The video's width over height, clamped to shapes a floating window can sensibly take (very tall phone
    /// videos and very wide banners get a window of at most 9:16 or 21:9).
    public static func aspect(of video: CGSize?) -> CGFloat {
        guard let video, video.width > 0, video.height > 0 else {
            return defaultAspect.width / defaultAspect.height
        }
        return min(max(video.width / video.height, 9.0 / 16.0), 21.0 / 9.0)
    }

    /// The window's frame on a screen whose usable area is `visibleFrame` (AppKit coordinates, origin at the
    /// bottom left). A `saved` frame (where you last left it) keeps its spot and width, with the new video's shape.
    public static func frame(video: CGSize?, visibleFrame: CGRect, saved: CGRect? = nil) -> CGRect {
        let aspect = aspect(of: video)
        let roomWidth = max(visibleFrame.width - margin * 2, minWidth)
        // A tall video on a short screen may end up narrower than `minWidth`: fitting the screen wins.
        let roomHeight = max(visibleFrame.height - margin * 2, 100)
        var width = saved?.width ?? (visibleFrame.width * 0.26)
        width = min(max(width, minWidth), maxWidth, roomWidth)
        var height = width / aspect
        if height > roomHeight {
            height = roomHeight
            width = height * aspect
        }
        let size = CGSize(width: width.rounded(), height: height.rounded())
        if let saved, visibleFrame.insetBy(dx: -1, dy: -1).contains(CGPoint(x: saved.midX, y: saved.midY)) {
            // Keep the corner it was left in: grow or shrink from the nearer edges.
            let x = saved.midX > visibleFrame.midX ? saved.maxX - size.width : saved.minX
            let y = saved.midY > visibleFrame.midY ? saved.maxY - size.height : saved.minY
            return clamp(CGRect(origin: CGPoint(x: x, y: y), size: size), to: visibleFrame)
        }
        return CGRect(x: visibleFrame.maxX - margin - size.width, y: visibleFrame.minY + margin,
                      width: size.width, height: size.height)
    }

    /// Moves a frame back onto the screen if it hangs off an edge.
    static func clamp(_ frame: CGRect, to visible: CGRect) -> CGRect {
        var frame = frame
        frame.origin.x = min(max(frame.minX, visible.minX), visible.maxX - frame.width)
        frame.origin.y = min(max(frame.minY, visible.minY), visible.maxY - frame.height)
        return frame
    }
}
