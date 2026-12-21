import BrowserCore
import Foundation

/// Why an import couldn't finish. Shown to the user as-is, so every case has a short, friendly description.
public enum ImportError: Error, LocalizedError, Sendable, Equatable {
    /// macOS blocks Wisp from the browser's folder until the user turns on Full Disk Access (Safari, sometimes others).
    case needsFullDiskAccess(browser: String)
    /// The file exists but couldn't be read or understood.
    case unreadable(browser: String, kind: ImportKind)
    /// The profile folder disappeared between detection and import.
    case profileNotFound(browser: String)

    public var errorDescription: String? {
        switch self {
        case .needsFullDiskAccess(let browser):
            "\(Brand.name) needs Full Disk Access to read \(browser)'s bookmarks and history."
        case .unreadable(let browser, let kind):
            "Couldn't read \(browser)'s \(kind.displayName.lowercased())."
        case .profileNotFound(let browser):
            "Couldn't find that \(browser) profile anymore."
        }
    }

    /// True for "you're not allowed to read this" errors (Foundation or POSIX), which mean Full Disk Access.
    static func isPermissionDenied(_ error: Error) -> Bool {
        let ns = error as NSError
        if ns.domain == NSCocoaErrorDomain, ns.code == NSFileReadNoPermissionError { return true }
        if ns.domain == NSPOSIXErrorDomain, ns.code == Int(EPERM) || ns.code == Int(EACCES) { return true }
        if let underlying = ns.userInfo[NSUnderlyingErrorKey] as? Error { return isPermissionDenied(underlying) }
        return false
    }
}
