import Testing
@testable import BrowserCore

@Suite struct BrandTests {
    @Test func renameKeepsTheOriginalProfile() {
        #expect(Brand.name == "Aeris")
        #expect(Brand.profileDirectory == "Wisp")
    }
}
