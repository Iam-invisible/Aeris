import Foundation
import Testing
@testable import BrowserCore

@Suite("Password strength")
struct PasswordStrengthTests {
    @Test(arguments: [
        "", "abc", "Ab1!xyz",                              // too short
        "password", "PASSWORD", "Password1", "qwerty123", "iloveyou", "letmein1", "football", "Welcome1",
        "kdmwpqrhsv", "MONKEYFUNX", "8395027461", // one kind of character and under 12
        "12345678", "87654321", "qwertyuiop", "asdfghjkl", "abcdefgh", "ZYXWVUTS", "lkjhgfdsa",
        "aaaaaaaa", "zzzzzzzzzzzzzzzz", "abcabcabcabc", "12121212", "!!!!!!!!!!!!",
    ])
    func weak(_ password: String) {
        #expect(PasswordStrength.isWeak(password), "\(password)")
    }

    @Test(arguments: [
        "correcthorsebattery", "Tr0ub4dor&3", "bmwk7-Pqxa2-zzr", "hunter22-pass", "Gx7#mPq2vL",
        "kdmw3N-pqrhsa-tvbcej", "my dog has fleas", "CorrectHorse",
        "MONKEYSAREFUN",                                   // one kind of character, but 12 or longer
    ])
    func strong(_ password: String) {
        #expect(!PasswordStrength.isWeak(password), "\(password)")
    }

    @Test func commonListIsSizeable() {
        #expect(PasswordStrength.common.count >= 150)
        #expect(PasswordStrength.common.allSatisfy { $0 == $0.lowercased() })
    }

    @Test func reusedAcrossDifferentSitesOnly() {
        let a = SavedLogin(host: "example.com", username: "a", password: "shared-Secret9")
        let aOtherHost = SavedLogin(host: "accounts.example.com", username: "b", password: "shared-Secret9")
        let b = SavedLogin(host: "example.org", username: "c", password: "shared-Secret9")
        let unique = SavedLogin(host: "example.net", username: "d", password: "only-mine-42X")
        let sameSiteOnly1 = SavedLogin(host: "shop.example.net", username: "e", password: "same-Site-77")
        let sameSiteOnly2 = SavedLogin(host: "www.example.net", username: "f", password: "same-Site-77")
        let alice = SavedLogin(host: "alice.github.io", username: "g", password: "pages-Pass-11")
        let bob = SavedLogin(host: "bob.github.io", username: "h", password: "pages-Pass-11")
        let reused = PasswordStrength.reused(in: [a, aOtherHost, b, unique, sameSiteOnly1, sameSiteOnly2, alice, bob])
        #expect(reused == [a.id, aOtherHost.id, b.id, alice.id, bob.id])
        #expect(PasswordStrength.reused(in: []).isEmpty)
    }

    @Test func report() {
        let weak = SavedLogin(host: "example.com", username: "a", password: "password")
        let weakReused = SavedLogin(host: "example.org", username: "b", password: "password")
        let fine = SavedLogin(host: "example.net", username: "c", password: "kdmw3N-pqrhsa-tvbcej")
        let report = PasswordStrength.report([weak, weakReused, fine])
        #expect(report == PasswordStrength.Report(weak: [weak.id, weakReused.id], reused: [weak.id, weakReused.id]))
    }
}
