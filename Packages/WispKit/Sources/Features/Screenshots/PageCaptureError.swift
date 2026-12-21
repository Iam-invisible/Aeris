import Foundation

/// Why a capture didn't produce an image, in words the app can show as-is.
public enum PageCaptureError: LocalizedError, Equatable, Sendable {
    /// The requested rectangle doesn't overlap the page.
    case emptyArea
    /// WebKit returned no usable snapshot.
    case snapshotFailed
    /// WebKit's PDF of the page couldn't be read.
    case pageImageFailed

    public var errorDescription: String? {
        switch self {
        case .emptyArea: "That area is empty. Try selecting a bigger part of the page."
        case .snapshotFailed: "Couldn't take a screenshot of this page."
        case .pageImageFailed: "Couldn't capture the whole page."
        }
    }
}
