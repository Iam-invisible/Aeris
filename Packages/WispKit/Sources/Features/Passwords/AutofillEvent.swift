import Foundation
import WebKit

/// What the page script reports. The site always comes from WebKit's record of the frame that sent the
/// message, never from the script, so a page can't claim to be another site.
public enum AutofillEvent: Equatable, Sendable {
    public enum Field: String, Sendable {
        /// A sign-in username, or the only field of a "username first" page.
        case username
        /// The username of a sign-up form.
        case newUsername
        case password
        /// A sign-up or change-password field (offers a strong password).
        case newPassword
        /// A verification code (one-time code) field.
        case code
    }

    public enum Key: String, Sendable { case up, down, enter, escape }

    /// A field was focused. `rect` is in the web view's viewport (CSS pixels, top-left origin); `username` is
    /// what's typed in the form's username field so far.
    case focus(Field, rect: CGRect, username: String)
    case blur
    case key(Key)
    /// A form with a password was sent. `isNew` when it was a sign-up or change-password form.
    case submit(username: String, password: String, isNew: Bool)

    /// Reads a message body from the script; nil for anything malformed.
    public init?(body: Any) {
        guard let dict = body as? [String: Any], let type = dict["type"] as? String else { return nil }
        switch type {
        case "focus":
            guard let raw = dict["field"] as? String, let field = Field(rawValue: raw),
                  let rect = dict["rect"] as? [String: Any] else { return nil }
            func number(_ key: String) -> CGFloat { CGFloat((rect[key] as? NSNumber)?.doubleValue ?? 0) }
            self = .focus(field, rect: CGRect(x: number("x"), y: number("y"), width: number("width"), height: number("height")),
                          username: String((dict["username"] as? String ?? "").prefix(512)))
        case "blur":
            self = .blur
        case "key":
            guard let raw = dict["key"] as? String, let key = Key(rawValue: raw) else { return nil }
            self = .key(key)
        case "submit":
            guard let password = dict["password"] as? String, !password.isEmpty, password.count <= 512 else { return nil }
            self = .submit(username: String((dict["username"] as? String ?? "").prefix(512)), password: password,
                           isNew: dict["isNew"] as? Bool ?? false)
        default:
            return nil
        }
    }
}

/// Receives the page script's messages and hands them to the app with the web view and the sending page's
/// URL (from WebKit). Only the main frame of http(s) pages is listened to.
@MainActor
public final class AutofillMessageHandler: NSObject, WKScriptMessageHandlerWithReply {
    /// Returns whether the suggestions menu is now showing (the script then lets arrow keys steer it).
    public typealias Receiver = @MainActor (AutofillEvent, WKWebView, URL) -> Bool

    private let receive: Receiver

    public init(receive: @escaping Receiver) {
        self.receive = receive
    }

    public func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage,
                                      replyHandler: @escaping @MainActor @Sendable (Any?, String?) -> Void) {
        let origin = message.frameInfo.securityOrigin
        guard message.frameInfo.isMainFrame, let webView = message.webView,
              ["https", "http"].contains(origin.protocol), !origin.host.isEmpty,
              let url = URL(string: "\(origin.protocol)://\(origin.host)\(origin.port > 0 ? ":\(origin.port)" : "")/"),
              let event = AutofillEvent(body: message.body) else {
            replyHandler(nil, nil)
            return
        }
        let menu = receive(event, webView, url)
        replyHandler(["menu": menu], nil)
    }
}
