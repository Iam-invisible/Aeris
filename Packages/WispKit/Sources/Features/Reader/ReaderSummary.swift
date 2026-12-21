import Foundation

/// A short summary shown in a card at the top of Reader. Reader doesn't make it (it knows nothing about the
/// assistant); the app passes one in while it's being written and once it's done.
public enum ReaderSummary: Equatable, Sendable {
    case loading
    case text(String)
    case failed(String)
}
