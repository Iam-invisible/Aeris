import CryptoKit
import Foundation

/// A time-based verification code setup (TOTP, RFC 6238), so a login can show its 6-digit code without a
/// separate authenticator app. Stored on `SavedLogin.otpAuth` as the standard `otpauth://totp/…` URL that
/// QR codes and other password managers use.
public struct OneTimeCode: Sendable, Equatable {
    /// The HMAC hash. Almost every site uses SHA-1.
    public enum Algorithm: String, Sendable, CaseIterable {
        case sha1, sha256, sha512
    }

    public var secret: Data
    public var digits: Int
    public var period: Int
    public var algorithm: Algorithm
    public var issuer: String?
    public var account: String?

    public init(secret: Data, digits: Int = 6, period: Int = 30, algorithm: Algorithm = .sha1,
                issuer: String? = nil, account: String? = nil) {
        self.secret = secret
        self.digits = digits
        self.period = period
        self.algorithm = algorithm
        self.issuer = issuer
        self.account = account
    }

    /// Parses `otpauth://totp/Issuer:account?secret=BASE32&issuer=…&digits=…&period=…&algorithm=…`.
    /// Nil for HOTP, a missing or bad secret, digits outside 6…8, a period under 1 or an unknown algorithm.
    public init?(otpAuthURL: String) {
        let text = otpAuthURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let components = URLComponents(string: text)
                ?? URLComponents(string: text.replacingOccurrences(of: " ", with: "%20")),
              components.scheme?.lowercased() == "otpauth", components.host?.lowercased() == "totp" else { return nil }
        var query: [String: String] = [:]
        for item in components.queryItems ?? [] where query[item.name.lowercased()] == nil {
            query[item.name.lowercased()] = item.value ?? ""
        }
        guard let secretText = query["secret"], let secret = Self.base32Decode(secretText) else { return nil }

        var digits = 6, period = 30, algorithm = Algorithm.sha1
        if let value = query["digits"] {
            guard let number = Int(value), (6...8).contains(number) else { return nil }
            digits = number
        }
        if let value = query["period"] {
            guard let number = Int(value), number >= 1 else { return nil }
            period = number
        }
        if let value = query["algorithm"] {
            guard let parsed = Algorithm(rawValue: value.lowercased()) else { return nil }
            algorithm = parsed
        }

        var label = components.percentEncodedPath
        if label.hasPrefix("/") { label.removeFirst() }
        label = label.removingPercentEncoding ?? label
        var labelIssuer: String?, account: String?
        if let colon = label.firstIndex(of: ":") {
            labelIssuer = Self.nonEmpty(String(label[..<colon]))
            account = Self.nonEmpty(String(label[label.index(after: colon)...]))
        } else {
            account = Self.nonEmpty(label)
        }
        let issuer = query["issuer"].flatMap(Self.nonEmpty) ?? labelIssuer
        self.init(secret: secret, digits: digits, period: period, algorithm: algorithm, issuer: issuer, account: account)
    }

    /// From a setup key the user pastes ("JBSW Y3DP-EHPK 3PXP"; spaces, dashes, lowercase and padding are fine).
    /// Uses the usual 6 digits every 30 seconds with SHA-1.
    public init?(setupKey: String, issuer: String?, account: String?) {
        guard let secret = Self.base32Decode(setupKey) else { return nil }
        self.init(secret: secret, issuer: issuer.flatMap(Self.nonEmpty), account: account.flatMap(Self.nonEmpty))
    }

    /// The `otpauth://` URL for this setup. Digits, period and algorithm are only included when not the default.
    public var otpAuthURL: String {
        var label = account.map(Self.encode) ?? ""
        if let issuer { label = Self.encode(issuer) + ":" + label }
        var url = "otpauth://totp/\(label)?secret=\(Self.base32Encode(secret))"
        if let issuer { url += "&issuer=\(Self.encode(issuer))" }
        if digits != 6 { url += "&digits=\(digits)" }
        if period != 30 { url += "&period=\(period)" }
        if algorithm != .sha1 { url += "&algorithm=\(algorithm.rawValue.uppercased())" }
        return url
    }

    /// The code shown at `date`, zero-padded to `digits`.
    public func code(at date: Date) -> String {
        let seconds = max(0, date.timeIntervalSince1970.rounded(.down))
        var counter = UInt64(seconds / Double(max(1, period))).bigEndian
        let message = withUnsafeBytes(of: &counter) { Data($0) }
        let key = SymmetricKey(data: secret)
        let mac: [UInt8] = switch algorithm {
        case .sha1: Array(HMAC<Insecure.SHA1>.authenticationCode(for: message, using: key))
        case .sha256: Array(HMAC<SHA256>.authenticationCode(for: message, using: key))
        case .sha512: Array(HMAC<SHA512>.authenticationCode(for: message, using: key))
        }
        let offset = Int(mac[mac.count - 1] & 0x0f)
        let binary = (Int(mac[offset]) & 0x7f) << 24 | Int(mac[offset + 1]) << 16
            | Int(mac[offset + 2]) << 8 | Int(mac[offset + 3])
        var modulus = 1
        for _ in 0..<max(1, digits) { modulus *= 10 }
        let code = String(binary % modulus)
        return String(repeating: "0", count: max(0, digits - code.count)) + code
    }

    /// Seconds until the code at `date` changes (1…period).
    public func secondsRemaining(at date: Date) -> Int {
        let period = max(1, period)
        let seconds = Int(date.timeIntervalSince1970.rounded(.down))
        return period - ((seconds % period) + period) % period
    }

    /// Decodes RFC 4648 base32, ignoring case, spaces, dashes and "=" padding. Nil for empty or invalid input.
    public static func base32Decode(_ s: String) -> Data? {
        var bytes: [UInt8] = []
        var buffer = 0, bits = 0, sawPadding = false
        for scalar in s.unicodeScalars {
            if CharacterSet.whitespacesAndNewlines.contains(scalar) || scalar == "-" { continue }
            if scalar == "=" { sawPadding = true; continue }
            guard !sawPadding, let value = base32Value(scalar) else { return nil }
            buffer = (buffer << 5) | value
            bits += 5
            if bits >= 8 {
                bits -= 8
                bytes.append(UInt8((buffer >> bits) & 0xff))
                buffer &= (1 << bits) - 1
            }
        }
        return bytes.isEmpty ? nil : Data(bytes)
    }

    // MARK: - Helpers

    private static let alphabet = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ234567")

    private static func base32Value(_ scalar: Unicode.Scalar) -> Int? {
        switch scalar.value {
        case 65...90: Int(scalar.value - 65)        // A–Z
        case 97...122: Int(scalar.value - 97)       // a–z
        case 50...55: Int(scalar.value - 50) + 26   // 2–7
        default: nil
        }
    }

    /// Base32 without padding, the way authenticator URLs carry it.
    static func base32Encode(_ data: Data) -> String {
        var result = "", buffer = 0, bits = 0
        for byte in data {
            buffer = (buffer << 8) | Int(byte)
            bits += 8
            while bits >= 5 {
                bits -= 5
                result.append(alphabet[(buffer >> bits) & 31])
            }
            buffer &= (1 << bits) - 1
        }
        if bits > 0 { result.append(alphabet[(buffer << (5 - bits)) & 31]) }
        return result
    }

    private static let unreserved = CharacterSet(charactersIn:
        "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~@")

    private static func encode(_ text: String) -> String {
        text.addingPercentEncoding(withAllowedCharacters: unreserved) ?? text
    }

    private static func nonEmpty(_ text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
