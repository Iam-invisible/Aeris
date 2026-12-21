import Foundation
import Testing
@testable import BrowserCore

@Suite("One-time codes")
struct OneTimeCodeTests {
    // RFC 6238 appendix B.
    private static let sha1Secret = Data("12345678901234567890".utf8)
    private static let sha256Secret = Data("12345678901234567890123456789012".utf8)
    private static let sha512Secret = Data("1234567890123456789012345678901234567890123456789012345678901234".utf8)
    private static let vectors: [(time: TimeInterval, sha1: String, sha256: String, sha512: String)] = [
        (59, "94287082", "46119246", "90693936"),
        (1_111_111_109, "07081804", "68084774", "25091201"),
        (1_111_111_111, "14050471", "67062674", "99943326"),
        (1_234_567_890, "89005924", "91819424", "93441116"),
        (2_000_000_000, "69279037", "90698825", "38618901"),
        (20_000_000_000, "65353130", "77737706", "47863826"),
    ]

    @Test func rfc6238Vectors() {
        let sha1 = OneTimeCode(secret: Self.sha1Secret, digits: 8)
        let sha256 = OneTimeCode(secret: Self.sha256Secret, digits: 8, algorithm: .sha256)
        let sha512 = OneTimeCode(secret: Self.sha512Secret, digits: 8, algorithm: .sha512)
        for vector in Self.vectors {
            let date = Date(timeIntervalSince1970: vector.time)
            #expect(sha1.code(at: date) == vector.sha1, "SHA1 at \(vector.time)")
            #expect(sha256.code(at: date) == vector.sha256, "SHA256 at \(vector.time)")
            #expect(sha512.code(at: date) == vector.sha512, "SHA512 at \(vector.time)")
        }
    }

    @Test func sixDigitCodesAreTheLastSixDigits() {
        let code = OneTimeCode(secret: Self.sha1Secret)
        #expect(code.code(at: Date(timeIntervalSince1970: 59)) == "287082")
        #expect(code.code(at: Date(timeIntervalSince1970: 1_111_111_109)) == "081804")  // keeps the leading zero
    }

    @Test func secondsRemaining() {
        let code = OneTimeCode(secret: Self.sha1Secret)
        #expect(code.secondsRemaining(at: Date(timeIntervalSince1970: 59)) == 1)
        #expect(code.secondsRemaining(at: Date(timeIntervalSince1970: 60)) == 30)
        #expect(code.secondsRemaining(at: Date(timeIntervalSince1970: 75.9)) == 15)
        let minute = OneTimeCode(secret: Self.sha1Secret, period: 60)
        #expect(minute.secondsRemaining(at: Date(timeIntervalSince1970: 61)) == 59)
    }

    @Test func base32() {
        #expect(OneTimeCode.base32Decode("GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ") == Self.sha1Secret)
        #expect(OneTimeCode.base32Decode("gezd gnbv-gy3t qojq gezd gnbv gy3t qojq") == Self.sha1Secret)
        #expect(OneTimeCode.base32Decode("MZXW6===") == Data("foo".utf8))
        #expect(OneTimeCode.base32Decode("MZXW6YTBOI======") == Data("foobar".utf8))
        #expect(OneTimeCode.base32Decode("MZXW6YTBOI") == Data("foobar".utf8))
        #expect(OneTimeCode.base32Decode("") == nil)
        #expect(OneTimeCode.base32Decode("ABC1") == nil)   // 1 isn't base32
        #expect(OneTimeCode.base32Decode("AB=CD") == nil)  // padding in the middle
        #expect(OneTimeCode.base32Encode(Data("foobar".utf8)) == "MZXW6YTBOI")
    }

    @Test func parsesOTPAuthURL() throws {
        let code = try #require(OneTimeCode(otpAuthURL:
            "otpauth://totp/Example%20Co:user%40example.com?secret=JBSWY3DPEHPK3PXP&issuer=Example%20Co&digits=8&period=60&algorithm=SHA256"))
        #expect(code.issuer == "Example Co")
        #expect(code.account == "user@example.com")
        #expect(code.digits == 8)
        #expect(code.period == 60)
        #expect(code.algorithm == .sha256)
        #expect(code.secret == OneTimeCode.base32Decode("JBSWY3DPEHPK3PXP"))

        let minimal = try #require(OneTimeCode(otpAuthURL: "otpauth://totp/user@example.com?secret=JBSWY3DPEHPK3PXP"))
        #expect(minimal.issuer == nil)
        #expect(minimal.account == "user@example.com")
        #expect(minimal.digits == 6 && minimal.period == 30 && minimal.algorithm == .sha1)

        let labelIssuer = try #require(OneTimeCode(otpAuthURL: "otpauth://totp/Shop:shopper?secret=JBSWY3DPEHPK3PXP"))
        #expect(labelIssuer.issuer == "Shop")
        #expect(labelIssuer.account == "shopper")
    }

    @Test func rejectsBadOTPAuthURLs() {
        #expect(OneTimeCode(otpAuthURL: "otpauth://hotp/A:b?secret=JBSWY3DPEHPK3PXP&counter=1") == nil)
        #expect(OneTimeCode(otpAuthURL: "otpauth://totp/A:b?secret=NOT-BASE32!") == nil)
        #expect(OneTimeCode(otpAuthURL: "otpauth://totp/A:b") == nil)
        #expect(OneTimeCode(otpAuthURL: "otpauth://totp/A:b?secret=JBSWY3DPEHPK3PXP&digits=5") == nil)
        #expect(OneTimeCode(otpAuthURL: "otpauth://totp/A:b?secret=JBSWY3DPEHPK3PXP&digits=9") == nil)
        #expect(OneTimeCode(otpAuthURL: "otpauth://totp/A:b?secret=JBSWY3DPEHPK3PXP&period=0") == nil)
        #expect(OneTimeCode(otpAuthURL: "otpauth://totp/A:b?secret=JBSWY3DPEHPK3PXP&algorithm=MD5") == nil)
        #expect(OneTimeCode(otpAuthURL: "https://example.com/?secret=JBSWY3DPEHPK3PXP") == nil)
        #expect(OneTimeCode(otpAuthURL: "") == nil)
    }

    @Test func setupKey() throws {
        let code = try #require(OneTimeCode(setupKey: "jbsw y3dp-ehpk 3pxp", issuer: "example.com", account: "user@example.com"))
        #expect(code.secret == OneTimeCode.base32Decode("JBSWY3DPEHPK3PXP"))
        #expect(code.digits == 6 && code.period == 30 && code.algorithm == .sha1)
        #expect(code.otpAuthURL == "otpauth://totp/example.com:user@example.com?secret=JBSWY3DPEHPK3PXP&issuer=example.com")
        #expect(OneTimeCode(setupKey: "JBSWY3DPEHPK3PXP====", issuer: nil, account: nil) != nil)
        #expect(OneTimeCode(setupKey: "not a key!", issuer: nil, account: nil) == nil)
        #expect(OneTimeCode(setupKey: "   ", issuer: nil, account: nil) == nil)
    }

    @Test func otpAuthURLRoundTrips() throws {
        let codes = [
            OneTimeCode(secret: Self.sha512Secret, digits: 8, period: 60, algorithm: .sha512, issuer: "Acme & Co", account: "user name@example.com"),
            OneTimeCode(secret: Self.sha1Secret),
            OneTimeCode(secret: Self.sha1Secret, issuer: "Only issuer"),
            OneTimeCode(secret: Self.sha256Secret, algorithm: .sha256, account: "just-account"),
        ]
        for code in codes {
            let parsed = try #require(OneTimeCode(otpAuthURL: code.otpAuthURL), "\(code.otpAuthURL)")
            #expect(parsed == code)
        }
    }
}
