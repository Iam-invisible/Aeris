import Foundation

/// A Chrome Web Store extension setup suggests.
public struct RecommendedExtension: Sendable, Equatable, Identifiable {
    public var id: String
    public var name: String
    /// One short line on what it's for.
    public var blurb: String
}

/// The extensions setup offers to everyone. Only ones checked in Wisp (docs/EXTENSIONS-COMPAT.md) belong
/// here, so a first-time user never starts with something broken.
public enum RecommendedExtensions {
    public static let all: [RecommendedExtension] = [
        RecommendedExtension(id: "nngceckbapebfimnlniiiahkandclblb", name: "Bitwarden",
                             blurb: "Free, open-source password manager"),
        RecommendedExtension(id: "eimadpbcbfnmbkopoojfekhnkhdbieeh", name: "Dark Reader",
                             blurb: "Dark mode for every website"),
        RecommendedExtension(id: "dbepggeogbaibhgnhhndojpepiihcmeb", name: "Vimium",
                             blurb: "Browse with the keyboard"),
        RecommendedExtension(id: "bcjindcccaagfpapjjmafapmmgkkhgoa", name: "JSON Formatter",
                             blurb: "Readable JSON for developers"),
    ]
}
