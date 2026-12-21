import Foundation

/// The result of Settings' Test button: loading a small page through the proxy, worded for people.
///
/// Why: a proxy that's off or mistyped makes every page in the Space fail (pages never go around it), so the
/// editor says up front whether it works and, if not, which part to fix.
public enum ProxyCheck: Equatable, Sendable {
    case works
    case cantConnect
    case needsSignIn
    case noAnswer
    case failed(code: Int)

    /// A tiny page that only says "Success", the one macOS itself loads to see whether it's online. Fetched
    /// through the proxy only when the user presses Test.
    public static let testURL = URL(string: "https://www.apple.com/library/test/success.html")!

    /// Reads what came back: an HTTP status, or a URL error code.
    public static func result(status: Int?, errorCode: Int?) -> ProxyCheck {
        if let status { return status == 407 ? .needsSignIn : (200..<400).contains(status) ? .works : .failed(code: status) }
        switch errorCode {
        // 306, 310, 311: CFNetwork's "couldn't use the HTTP(S) proxy" errors.
        case URLError.cannotConnectToHost.rawValue, URLError.cannotFindHost.rawValue,
             URLError.networkConnectionLost.rawValue, 306, 310, 311:
            return .cantConnect
        // 307: bad proxy credentials; 122, 124: the SOCKS5 server refused the sign-in; 80: POSIX EAUTH, which
        // is what Network reports when a SOCKS5 server turns the username and password down.
        case URLError.userAuthenticationRequired.rawValue, 307, 122, 124, 80:
            return .needsSignIn
        case URLError.timedOut.rawValue: return .noAnswer
        default: return .failed(code: errorCode ?? 0)
        }
    }

    public var isSuccess: Bool { self == .works }

    public var message: String {
        switch self {
        case .works: "It works. Pages here will come from the proxy's address."
        case .cantConnect: "Couldn't connect to the proxy. Check the server and port, and that the proxy is running."
        case .needsSignIn: "The proxy turned down the username and password."
        case .noAnswer: "The proxy didn't answer in time."
        case .failed(let code): "Couldn't load a page through the proxy (error \(code))."
        }
    }
}
