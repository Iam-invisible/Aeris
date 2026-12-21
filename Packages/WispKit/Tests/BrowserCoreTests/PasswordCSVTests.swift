import Foundation
import Testing
@testable import BrowserCore

@Suite("Password CSV")
struct PasswordCSVTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private let bareKeyURL = "otpauth://totp/example.com:user@example.com?secret=JBSWY3DPEHPK3PXP&issuer=example.com"

    // MARK: - Fixtures (synthetic data only)

    static let chrome = #"""
        name,url,username,password,note
        example.com,https://www.example.com/login,user@example.com,"pass,word",
        Shop,https://shop.example.org/,shopper,"He said ""hi""","Line one
        line two"
        ,https://example.net,,no-username-pass,
        nohost,,someone,secret123,
        nopass,https://example.com/,someone,,
        example.com,https://www.example.com/login,user@example.com,"pass,word",

        """#

    static let safari = "\u{FEFF}Title,URL,Username,Password,Notes,OTPAuth\r\n"
        + "example.com (user@example.com),https://example.com/,user@example.com,Secret-Pass1,,"
        + "otpauth://totp/example.com:user@example.com?secret=JBSWY3DPEHPK3PXP&issuer=example.com\r\n"
        + "accounts.example.org,https://accounts.example.org/,,Another-Pass2,\"Some note, with a comma\",\r\n"

    static let firefox = #"""
        "url","username","password","httpRealm","formActionOrigin","guid","timeCreated","timeLastUsed","timePasswordChanged"
        "https://www.example.com","user@example.com","fx-Pass-1",,"https://www.example.com","{00000000-0000-0000-0000-000000000001}","1600000000000","1700000000000","1650000000000"
        "chrome://FirefoxAccounts","abc","fx-sync",,,"{00000000-0000-0000-0000-000000000002}","1600000000000","1600000000000","1600000000000"
        "http://192.168.1.1","admin","router-Pass-9","Router",,"{00000000-0000-0000-0000-000000000003}","","",""
        """#

    static let bitwarden = #"""
        folder,favorite,type,name,notes,fields,reprompt,login_uri,login_username,login_password,login_totp
        ,,login,Example,"Line one
        line two",,0,https://example.com,user@example.com,hunter22-pass,JBSWY3DPEHPK3PXP
        ,,note,Secure note,secret stuff,,0,,,,
        Work,1,login,Shop,,,0,"https://shop.example.org/login,https://alt.example.org",shopper,"pa,ss""word",otpauth://totp/Shop:shopper?secret=JBSWY3DPEHPK3PXP&issuer=Shop
        ,,card,Card,,,0,,,,
        """#

    static let onePassword = #"""
        Title,Url,Username,Password,OTPAuth,Favorite,Archived,Tags,Notes
        Example,example.com,user@example.com,op-Pass-1,,false,false,,note here
        Shop,https://shop.example.org,shopper,op-Pass-2,otpauth://totp/Shop:shopper?secret=JBSWY3DPEHPK3PXP,true,false,"work,shopping",
        """#

    static let lastPass = #"""
        url,username,password,totp,extra,name,grouping,fav
        https://example.com/login,user@example.com,lp-Pass-1,JBSWY3DPEHPK3PXP,,Example,Personal,0
        http://sn,,,,"NoteType:Server",Server note,Notes,0
        http://sn,,something,,secure note body,Note two,Notes,0
        """#

    // MARK: - Rows

    @Test func rowsHandleQuotesAndLineEnds() {
        let text = "a,b\r\n\"c,d\",\"e\"\"f\"\n\n\"multi\nline\",x\r\n\"crlf\r\ninside\",\n\r\nlast,"
        #expect(PasswordCSV.rows(text) == [
            ["a", "b"], ["c,d", "e\"f"], ["multi\nline", "x"], ["crlf\r\ninside", ""], ["last", ""],
        ])
        #expect(PasswordCSV.rows("\u{FEFF}x,y") == [["x", "y"]])
        #expect(PasswordCSV.rows("") == [])
        #expect(PasswordCSV.rows("\n\r\n\n") == [])
        #expect(PasswordCSV.rows("\"\"\"quoted\"\"\"") == [["\"quoted\""]])
        #expect(PasswordCSV.rows("a,\"\",c") == [["a", "", "c"]])
    }

    // MARK: - Formats

    @Test func chrome() throws {
        let result = try PasswordCSV.parse(Self.chrome, now: now)
        #expect(result.format == "Chrome")
        #expect(result.skipped == 2)
        #expect(result.logins.count == 3)  // the duplicate collapsed
        let first = result.logins[0]
        #expect(first.host == "www.example.com")
        #expect(first.username == "user@example.com")
        #expect(first.password == "pass,word")
        #expect(first.created == now && first.modified == now && first.lastUsed == nil)
        #expect(result.logins[1].password == "He said \"hi\"")
        #expect(result.logins[1].notes == "Line one\nline two")
        #expect(result.logins[2].host == "example.net")
        #expect(result.logins[2].username == "")
    }

    @Test func safari() throws {
        let result = try PasswordCSV.parse(Self.safari, now: now)
        #expect(result.format == "Safari")
        #expect(result.skipped == 0)
        #expect(result.logins.map(\.host) == ["example.com", "accounts.example.org"])
        #expect(result.logins[0].otpAuth == bareKeyURL)
        #expect(result.logins[1].otpAuth == nil)
        #expect(result.logins[1].notes == "Some note, with a comma")
    }

    @Test func firefox() throws {
        let result = try PasswordCSV.parse(Self.firefox, now: now)
        #expect(result.format == "Firefox")
        #expect(result.skipped == 1)  // the chrome:// sync entry
        let login = result.logins[0]
        #expect(login.host == "www.example.com")
        #expect(login.created == Date(timeIntervalSince1970: 1_600_000_000))
        #expect(login.modified == Date(timeIntervalSince1970: 1_650_000_000))
        #expect(login.lastUsed == Date(timeIntervalSince1970: 1_700_000_000))
        let router = result.logins[1]
        #expect(router.host == "192.168.1.1")
        #expect(router.created == now && router.lastUsed == nil)
    }

    @Test func bitwarden() throws {
        let result = try PasswordCSV.parse(Self.bitwarden, now: now)
        #expect(result.format == "Bitwarden")
        #expect(result.skipped == 2)  // the note and the card
        #expect(result.logins.count == 2)
        #expect(result.logins[0].notes == "Line one\nline two")
        #expect(result.logins[0].otpAuth == bareKeyURL)
        #expect(result.logins[1].host == "shop.example.org")
        #expect(result.logins[1].password == "pa,ss\"word")
        #expect(result.logins[1].otpAuth == "otpauth://totp/Shop:shopper?secret=JBSWY3DPEHPK3PXP&issuer=Shop")
    }

    @Test func onePassword() throws {
        let result = try PasswordCSV.parse(Self.onePassword, now: now)
        #expect(result.format == "1Password")
        #expect(result.logins.map(\.host) == ["example.com", "shop.example.org"])  // no scheme → https
        #expect(result.logins[0].notes == "note here")
        #expect(result.logins[1].otpAuth == "otpauth://totp/Shop:shopper?secret=JBSWY3DPEHPK3PXP")
    }

    @Test func lastPass() throws {
        let result = try PasswordCSV.parse(Self.lastPass, now: now)
        #expect(result.format == "LastPass")
        #expect(result.skipped == 2)  // both secure notes
        #expect(result.logins.count == 1)
        #expect(result.logins[0].otpAuth == bareKeyURL)
        let url = try #require(result.logins[0].otpAuth)
        let code = try #require(OneTimeCode(otpAuthURL: url))
        #expect(code.issuer == "example.com" && code.account == "user@example.com")
    }

    @Test func genericColumns() throws {
        let result = try PasswordCSV.parse("URL,Username,Password\nhttps://example.com,someone,generic-1\n", now: now)
        #expect(result.format == "CSV")
        #expect(result.logins.first?.host == "example.com")
        let aliases = try PasswordCSV.parse("Website,Email,Password\nexample.org/login,a@example.org,generic-2", now: now)
        #expect(aliases.format == "CSV")
        #expect(aliases.logins.first?.host == "example.org")
        #expect(aliases.logins.first?.username == "a@example.org")
    }

    @Test func badTOTPIsDropped() throws {
        let result = try PasswordCSV.parse("url,username,password,totp,extra,name,grouping,fav\n"
            + "https://example.com,a,lp-Pass-2,not base32!,,,,0", now: now)
        #expect(result.logins.first?.otpAuth == nil)
    }

    @Test func failures() {
        #expect(throws: PasswordCSV.Failure.empty) { try PasswordCSV.parse("") }
        #expect(throws: PasswordCSV.Failure.empty) { try PasswordCSV.parse("\n\n") }
        #expect(throws: PasswordCSV.Failure.empty) { try PasswordCSV.parse("name,url,username,password,note\n") }
        #expect(throws: PasswordCSV.Failure.unknownColumns) { try PasswordCSV.parse("foo,bar\n1,2") }
        #expect(throws: PasswordCSV.Failure.unknownColumns) { try PasswordCSV.parse("url,username\nhttps://example.com,a") }
    }

    // MARK: - Export

    @Test func exportFormat() {
        let logins = [
            SavedLogin(host: "example.org", username: "b", password: "plain-Pass1"),
            SavedLogin(host: "example.com", username: "z", password: "with,comma", notes: "say \"hi\"\nbye"),
            SavedLogin(host: "example.com", username: "a", password: "x", otpAuth: bareKeyURL),
        ]
        #expect(PasswordCSV.export(logins) == #"""
            Title,URL,Username,Password,Notes,OTPAuth
            example.com,https://example.com/,a,x,,\#(bareKeyURL)
            example.com,https://example.com/,z,"with,comma","say ""hi""
            bye",
            example.org,https://example.org/,b,plain-Pass1,,

            """#)
    }

    @Test func exportRoundTrips() throws {
        let logins = [
            SavedLogin(host: "accounts.example.com", username: "user@example.com", password: "Secret-Pass1",
                       notes: "Line one\r\nline, two \"quoted\"", otpAuth: bareKeyURL),
            SavedLogin(host: "example.org", username: "", password: " leading and trailing spaces "),
            SavedLogin(host: "localhost", username: "dev", password: "dev-Pass-3"),
            SavedLogin(host: "192.168.1.1", username: "admin", password: "router-Pass-9"),
            SavedLogin(host: "alice.github.io", username: "alice", password: "pages-Pass-11", notes: ","),
        ]
        let result = try PasswordCSV.parse(PasswordCSV.export(logins), now: now)
        #expect(result.format == "Safari")
        #expect(result.skipped == 0)
        struct Key: Hashable { var host, username, password, notes: String; var otp: String? }
        let keys = { (list: [SavedLogin]) in Set(list.map { Key(host: $0.host, username: $0.username, password: $0.password,
                                                                notes: $0.notes, otp: $0.otpAuth) }) }
        #expect(keys(result.logins) == keys(logins))
    }
}
