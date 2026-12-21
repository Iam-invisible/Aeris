import Foundation
import Testing
@testable import BrowserCore

@Suite("Pwned Passwords answers")
struct PwnedPasswordsTests {
    @Test func splitsAHashIntoWhatIsSentAndWhatIsKept() throws {
        let parts = try #require(PwnedPasswords.split(hash: "5baa61e4c9b93f3f0682250b6cf8331b7ee68fd8"))
        #expect(parts.prefix == "5BAA6")
        #expect(parts.suffix == "1E4C9B93F3F0682250B6CF8331B7EE68FD8")
        #expect(PwnedPasswords.rangeURL(prefix: parts.prefix).absoluteString == "https://api.pwnedpasswords.com/range/5BAA6")
        #expect(PwnedPasswords.split(hash: "not a hash") == nil)
        #expect(PwnedPasswords.split(hash: String(repeating: "G", count: 40)) == nil)
    }

    @Test func readsCountsAndSkipsPadding() {
        let body = """
        0018A45C4D1DEF81644B54AB7F969B88D65:1\r
        1E4C9B93F3F0682250B6CF8331B7EE68FD8:9545824\r
        011053FD0102E94D6AE2F8B83D76FAF94F6:0\r
        garbage line\r
        00D4F6E8FA6EECAD2A3AA415EEC418D38EC:2
        """
        let counts = PwnedPasswords.parse(body)
        #expect(counts == ["0018A45C4D1DEF81644B54AB7F969B88D65": 1,
                           "1E4C9B93F3F0682250B6CF8331B7EE68FD8": 9_545_824,
                           "00D4F6E8FA6EECAD2A3AA415EEC418D38EC": 2])
    }
}
