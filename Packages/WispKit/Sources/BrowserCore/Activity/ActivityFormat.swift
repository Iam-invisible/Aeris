import Foundation

/// Short, Activity Monitor-style labels for memory and CPU. Fixed formats (not locale-aware) so the columns
/// stay narrow and line up.
public enum ActivityFormat {
    private static let megabyte = 1024.0 * 1024
    private static let gigabyte = megabyte * 1024

    /// Base 1024. Under 1 GB → whole MB ("312 MB", "0 MB"); else one decimal ("1.2 GB").
    public static func memory(_ bytes: UInt64) -> String {
        let value = Double(bytes)
        let megabytes = (value / megabyte).rounded()
        if value < gigabyte, megabytes < 1024 {
            return "\(Int(megabytes)) MB"
        }
        return String(format: "%.1f GB", value / gigabyte)
    }

    /// < 0.1 → "0%"; < 10 → one decimal ("3.2%"); else whole ("45%"). Use "." as decimal separator regardless of locale.
    public static func cpu(_ percent: Double) -> String {
        guard percent.isFinite, percent >= 0.1 else { return "0%" }
        // String(format:) without a locale always uses ".".
        if percent < 10 {
            let tenths = (percent * 10).rounded() / 10
            if tenths < 10 { return String(format: "%.1f%%", tenths) }
        }
        return String(format: "%.0f%%", percent.rounded())
    }
}
