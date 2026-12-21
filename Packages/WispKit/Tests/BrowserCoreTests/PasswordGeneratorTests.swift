import Foundation
import Testing
@testable import BrowserCore

@Suite("Password generator")
struct PasswordGeneratorTests {
    /// SplitMix64, so runs are repeatable.
    struct SeededGenerator: RandomNumberGenerator {
        var state: UInt64
        mutating func next() -> UInt64 {
            state &+= 0x9E37_79B9_7F4A_7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            return z ^ (z >> 31)
        }
    }

    private func checkShape(_ password: String) {
        #expect(password.count == 20)
        let groups = password.split(separator: "-", omittingEmptySubsequences: false)
        #expect(groups.count == 3 && groups.allSatisfy { $0.count == 6 })
        let letters = password.filter { $0 != "-" }
        #expect(letters.filter(\.isUppercase).count == 1)
        #expect(letters.filter(\.isNumber).count == 1)
        #expect(letters.filter(\.isLowercase).count == 16)
        #expect(!password.contains { "lIO01".contains($0) })
        #expect(!PasswordStrength.isWeak(password))
    }

    @Test func shapeAndStrength() {
        var rng = SeededGenerator(state: 42)
        for _ in 0..<500 { checkShape(PasswordGenerator.strong(using: &rng)) }
        for _ in 0..<20 { checkShape(PasswordGenerator.strong()) }
    }

    @Test func seededIsRepeatableAndVaried() {
        var first = SeededGenerator(state: 7), second = SeededGenerator(state: 7)
        #expect(PasswordGenerator.strong(using: &first) == PasswordGenerator.strong(using: &second))
        let many = (0..<200).map { _ in PasswordGenerator.strong() }
        #expect(Set(many).count == many.count)
    }

    @Test func uppercaseAndDigitMoveAround() {
        var rng = SeededGenerator(state: 99)
        var upperSpots: Set<Int> = [], digitSpots: Set<Int> = []
        for _ in 0..<300 {
            let characters = Array(PasswordGenerator.strong(using: &rng))
            upperSpots.insert(characters.firstIndex(where: \.isUppercase)!)
            digitSpots.insert(characters.firstIndex(where: \.isNumber)!)
        }
        #expect(upperSpots.count == 18 && digitSpots.count == 18)
    }
}
