import Foundation

/// A finished, failed or cancelled download, kept in the downloads list across launches.
/// In-progress downloads live only in memory; a record is written once the download ends, so the list can
/// show what you downloaded (and let you find the file again) after Wisp restarts.
public struct DownloadRecord: Codable, Equatable, Sendable, Identifiable {
    /// How the download ended.
    public enum Outcome: String, Codable, Sendable {
        case finished, failed, cancelled
    }

    public var id: UUID
    public var filename: String
    /// Where the file was (or would have been) saved.
    public var destination: URL
    /// The page or file address the download came from, when known.
    public var sourceURL: URL?
    public var started: Date
    public var ended: Date
    public var outcome: Outcome
    /// A short explanation for a failed download, shown under its name.
    public var failureReason: String?
    /// Bytes received (the file size for a finished download).
    public var bytes: Int64

    public init(id: UUID = UUID(), filename: String, destination: URL, sourceURL: URL?, started: Date, ended: Date,
                outcome: Outcome, failureReason: String? = nil, bytes: Int64) {
        self.id = id
        self.filename = filename
        self.destination = destination
        self.sourceURL = sourceURL
        self.started = started
        self.ended = ended
        self.outcome = outcome
        self.failureReason = failureReason
        self.bytes = bytes
    }
}
