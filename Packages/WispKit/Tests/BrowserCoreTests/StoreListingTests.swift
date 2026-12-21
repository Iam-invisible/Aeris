import BrowserCore
import Foundation
import Testing

@Suite struct StoreListingTests {
    private func listing(_ id: String, _ tags: [String], _ kind: StoreListing.Kind = .action) throws -> StoreListing {
        let values: [String: Any] = ["id": id, "title": id, "summary": "", "symbol": "", "category": "Demo",
                                     "tags": tags, "kind": kind.rawValue, "bytes": 2, "sha256": String(repeating: "1", count: 64)]
        return try JSONDecoder().decode(StoreListing.self, from: JSONSerialization.data(withJSONObject: values))
    }

    @Test func rankingUsesOnlyKnownPackagesAndDoesNotSuggestReplacements() throws {
        let items = try [listing("read", ["reading", "study"]), listing("quiz", ["study"]),
                         listing("notes", ["study", "reading"]), listing("other", ["music"]),
                         listing("filter.one", ["reading"], .style), listing("filter.two", ["reading"], .style)]
        #expect(StoreListing.recommendations(in: items, installed: ["unknown"]).isEmpty)
        let picks = StoreListing.recommendations(in: items, installed: ["read","filter.one"])
        #expect(picks.map(\.id) == ["notes","quiz"])
        #expect(StoreListing.recommendations(in: items, installed: ["notes"], limit: 1).first?.id == "read")
    }

    @Test func untrustedPathsAreNeverPackageNames() throws {
        for invalid in ["", "../escape", "/absolute", "nested/name", "two..dots", ".secret", "test%2f"] {
            #expect(try !listing(invalid, []).valid)
        }
    }
}
