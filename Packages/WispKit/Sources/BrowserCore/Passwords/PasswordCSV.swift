import Foundation

/// Moves passwords in and out of Wisp as CSV, the one format every browser and password manager can export.
/// Import recognizes each app's column names; export writes Apple Passwords' format, which the others import.
public enum PasswordCSV {
    /// What an import found.
    public struct ImportResult: Sendable, Equatable {
        public var logins: [SavedLogin]
        /// Rows left out: no usable website, no password, or not a login (notes, cards).
        public var skipped: Int
        /// Which app the file seems to come from ("Chrome", "Safari", "Firefox", "Bitwarden", "1Password",
        /// "LastPass", or "CSV").
        public var format: String

        public init(logins: [SavedLogin], skipped: Int, format: String) {
            self.logins = logins
            self.skipped = skipped
            self.format = format
        }
    }

    public enum Failure: Error, Equatable, Sendable {
        /// The file has no rows, or only a header.
        case empty
        /// No website and password columns were found.
        case unknownColumns
    }

    // MARK: - Reading

    /// Splits CSV text into rows of fields (RFC 4180): quoted fields may hold commas, quotes (doubled) and
    /// line breaks. Accepts "\n", "\r\n" and "\r" line ends, drops a byte-order mark and skips blank lines.
    public static func rows(_ text: String) -> [[String]] {
        var rows: [[String]] = []
        var row: [String] = []
        var field = ""
        var inQuotes = false
        var characters = text.makeIterator()
        var pending: Character? = nil
        var atStart = true

        func endRow() {
            row.append(field)
            field = ""
            if !(row.count == 1 && row[0].isEmpty) { rows.append(row) }
            row = []
        }

        while let character = pending ?? characters.next() {
            pending = nil
            if atStart {
                atStart = false
                if character == "\u{FEFF}" { continue }
            }
            if inQuotes {
                if character == "\"" {
                    let next = characters.next()
                    if next == "\"" { field.append("\"") } else { inQuotes = false; pending = next }
                } else {
                    field.append(character)
                }
                continue
            }
            switch character {
            case "\"" where field.isEmpty: inQuotes = true
            case ",": row.append(field); field = ""
            case "\n", "\r\n", "\r": endRow()
            default: field.append(character)
            }
        }
        if !field.isEmpty || !row.isEmpty { endRow() }
        return rows
    }

    /// Reads an exported password file. Throws `.empty` for a file with no data rows and `.unknownColumns`
    /// when its header has no website and password columns. Exact duplicates in the file become one login.
    public static func parse(_ text: String, now: Date = Date()) throws -> ImportResult {
        var rows = rows(text)
        guard !rows.isEmpty else { throw Failure.empty }
        let header = rows.removeFirst()
        guard let columns = Columns(header: header) else { throw Failure.unknownColumns }
        guard !rows.isEmpty else { throw Failure.empty }

        var logins: [SavedLogin] = []
        var seen: Set<[String]> = []
        var skipped = 0
        for row in rows {
            guard let login = columns.login(from: row, now: now) else { skipped += 1; continue }
            if seen.insert([login.host, login.username, login.password]).inserted { logins.append(login) }
        }
        return ImportResult(logins: logins, skipped: skipped, format: columns.format)
    }

    // MARK: - Writing

    /// Writes logins in Apple Passwords' format (`Title,URL,Username,Password,Notes,OTPAuth`), sorted by host
    /// then username. The text holds every password in the clear; the caller warns before saving it.
    public static func export(_ logins: [SavedLogin]) -> String {
        let sorted = logins.sorted { a, b in
            a.host != b.host ? a.host < b.host : a.username < b.username
        }
        var lines = ["Title,URL,Username,Password,Notes,OTPAuth"]
        for login in sorted {
            let host = login.host.contains(":") ? "[\(login.host)]" : login.host
            let fields = [login.host, "https://\(host)/", login.username, login.password, login.notes, login.otpAuth ?? ""]
            lines.append(fields.map(quoted).joined(separator: ","))
        }
        return lines.joined(separator: "\n") + "\n"
    }

    private static func quoted(_ field: String) -> String {
        let needsQuotes = field.contains { $0 == "," || $0 == "\"" || $0.isNewline }
            || field.first?.isWhitespace == true || field.last?.isWhitespace == true
        guard needsQuotes else { return field }
        return "\"" + field.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }

    // MARK: - Columns

    /// Where each value lives in one app's export.
    private struct Columns {
        var format: String
        var url: Int
        var password: Int
        var username: Int?
        var notes: Int?
        var totp: Int?
        /// Bitwarden: only "login" rows are logins.
        var type: Int?
        /// Firefox: milliseconds since 1970.
        var created: Int?
        var changed: Int?
        var lastUsed: Int?

        init?(header: [String]) {
            let names = header.map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
            func index(_ candidates: String...) -> Int? {
                for candidate in candidates { if let i = names.firstIndex(of: candidate) { return i } }
                return nil
            }
            let has = { (name: String) in names.contains(name) }

            var url: Int?, password: Int?
            if has("login_uri") || has("login_password") {
                format = "Bitwarden"
                url = index("login_uri"); username = index("login_username"); password = index("login_password")
                notes = index("notes"); totp = index("login_totp"); type = index("type")
            } else if has("httprealm") || has("formactionorigin") || has("timepasswordchanged") {
                format = "Firefox"
                url = index("url", "hostname"); username = index("username"); password = index("password")
                created = index("timecreated"); changed = index("timepasswordchanged"); lastUsed = index("timelastused")
            } else if has("grouping") || (has("extra") && has("url")) {
                format = "LastPass"
                url = index("url"); username = index("username"); password = index("password")
                notes = index("extra"); totp = index("totp")
            } else if has("title") {
                // 1Password writes "Url" plus Favorite/Archived/Tags; Apple Passwords writes "URL".
                let onePassword = header.contains { $0.trimmingCharacters(in: .whitespaces) == "Url" }
                    || has("favorite") || has("archived") || has("tags")
                format = onePassword ? "1Password" : "Safari"
                url = index("url", "website"); username = index("username"); password = index("password")
                notes = index("notes", "note"); totp = index("otpauth", "otp", "totp")
            } else if has("name") && has("url") && has("username") && has("password") {
                format = "Chrome"
                url = index("url"); username = index("username"); password = index("password"); notes = index("note", "notes")
            } else {
                format = "CSV"
                url = index("url", "website", "uri", "site", "login_uri", "hostname", "origin")
                username = index("username", "login", "user", "email", "user name", "login_username")
                password = index("password", "pass", "login_password")
                notes = index("notes", "note", "extra", "comments")
                totp = index("otpauth", "totp", "otp", "login_totp")
            }
            guard let url, let password else { return nil }
            self.url = url
            self.password = password
        }

        func login(from row: [String], now: Date) -> SavedLogin? {
            func value(_ index: Int?) -> String {
                guard let index, index < row.count else { return "" }
                return row[index]
            }
            func trimmed(_ index: Int?) -> String { value(index).trimmingCharacters(in: .whitespacesAndNewlines) }

            if type != nil, trimmed(type).lowercased() != "login" { return nil }
            let secret = value(self.password)
            guard !secret.isEmpty else { return nil }
            // Bitwarden joins several website addresses with commas; the first is the main one.
            let address = trimmed(url).split(separator: ",").first.map {
                String($0).trimmingCharacters(in: .whitespaces)
            } ?? ""
            guard address.lowercased() != "http://sn", let host = PasswordCSV.host(fromAddress: address) else { return nil }

            let user = trimmed(self.username)
            let createdDate = PasswordCSV.date(milliseconds: trimmed(self.created)) ?? now
            let modifiedDate = PasswordCSV.date(milliseconds: trimmed(changed)) ?? createdDate
            return SavedLogin(host: host, username: user, password: secret, notes: value(notes),
                              otpAuth: PasswordCSV.otpAuth(trimmed(totp), host: host, username: user),
                              created: createdDate, modified: modifiedDate,
                              lastUsed: PasswordCSV.date(milliseconds: trimmed(lastUsed)))
        }
    }

    // MARK: - Values

    /// A host from an exported website address; addresses without a scheme are taken as https.
    static func host(fromAddress address: String) -> String? {
        guard !address.isEmpty else { return nil }
        let full = address.contains("://") ? address : "https://" + address
        return URL(string: full).flatMap(LoginSite.host(of:))
    }

    private static func date(milliseconds text: String) -> Date? {
        guard let value = Double(text), value > 0 else { return nil }
        return Date(timeIntervalSince1970: value / 1000)
    }

    /// Keeps an `otpauth://` URL as it is and turns a bare setup key into one.
    private static func otpAuth(_ text: String, host: String, username: String) -> String? {
        guard !text.isEmpty else { return nil }
        if text.lowercased().hasPrefix("otpauth://") { return text }
        return OneTimeCode(setupKey: text, issuer: host, account: username)?.otpAuthURL
    }
}
