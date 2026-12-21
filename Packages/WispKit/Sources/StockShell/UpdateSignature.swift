import Foundation
import Security
import BrowserCore

/// The running app supplies the trust requirement. GitHub metadata alone cannot authorize code.
enum UpdateSignature {
    private static let flags = SecCSFlags(rawValue: kSecCSStrictValidate | kSecCSCheckAllArchitectures | kSecCSCheckNestedCode)

    private static func running() throws -> SecStaticCode {
        var live: SecCode?
        var code: SecStaticCode?
        guard SecCodeCopySelf([], &live) == errSecSuccess, let live,
              SecCodeCopyStaticCode(live, [], &code) == errSecSuccess, let code
        else { throw UpdateFailure.signature }
        return code
    }

    static func runningRequirement() throws -> SecRequirement {
        var requirement: SecRequirement?
        guard SecCodeCopyDesignatedRequirement(try running(), [], &requirement) == errSecSuccess,
              let requirement else { throw UpdateFailure.signature }
        return requirement
    }

    private static func code(_ url: URL) throws -> SecStaticCode {
        var code: SecStaticCode?
        guard SecStaticCodeCreateWithPath(url as CFURL, [], &code) == errSecSuccess, let code
        else { throw UpdateFailure.signature }
        return code
    }

    private static func teamRequirement() throws -> SecRequirement {
        var info: CFDictionary?
        var requirement: SecRequirement?
        guard SecCodeCopySigningInformation(try running(), SecCSFlags(rawValue: kSecCSSigningInformation), &info) == errSecSuccess,
              let team = (info as? [String: Any])?[kSecCodeInfoTeamIdentifier as String] as? String,
              team.count == 10, team.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber) })
        else { throw UpdateFailure.signature }
        let rule = "anchor apple generic and certificate leaf[subject.OU] = \"\(team)\""
        guard SecRequirementCreateWithString(rule as CFString, [], &requirement) == errSecSuccess,
              let requirement else { throw UpdateFailure.signature }
        return requirement
    }

    static func checkTeam(_ url: URL) throws {
        guard SecStaticCodeCheckValidity(try code(url), flags, try teamRequirement()) == errSecSuccess
        else { throw UpdateFailure.signature }
    }

    static func verify(_ candidate: URL, installed: URL, expected: AerisVersion) throws {
        let original = try code(installed)
        guard CFEqual(original, try running()), SecStaticCodeCheckValidity(original, flags, nil) == errSecSuccess,
              SecStaticCodeCheckValidity(try code(candidate), flags, try runningRequirement()) == errSecSuccess
        else { throw UpdateFailure.signature }
        try checkTeam(candidate)
        let bytes = try Data(contentsOf: candidate.appending(path: "Contents/Info.plist"))
        guard let info = try PropertyListSerialization.propertyList(from: bytes, format: nil) as? [String: Any],
              let identifier = Bundle.main.bundleIdentifier, info["CFBundleIdentifier"] as? String == identifier,
              info["CFBundleExecutable"] as? String == "Aeris",
              let version = info["AerisReleaseTag"] as? String, AerisVersion(version) == expected,
              let current = Bundle.main.object(forInfoDictionaryKey: "AerisReleaseTag") as? String,
              let installedVersion = AerisVersion(current), expected > installedVersion
        else { throw UpdateFailure.version }
        if let minimum = info["LSMinimumSystemVersion"] as? String {
            let os = ProcessInfo.processInfo.operatingSystemVersion
            let actual = "\(os.majorVersion).\(os.minorVersion).\(os.patchVersion)"
            guard actual.compare(minimum, options: .numeric) != .orderedAscending else { throw UpdateFailure.system }
        }
    }
}
