import AppKit
import BrowserCore
import DesignSystem

/// Answers a site that wants the camera, microphone or location: from what you chose before, else by asking in the
/// tab's window. macOS still asks once whether Wisp itself may use them (that prompt is the system's).
@MainActor
enum SitePermissionPrompt {
    enum Answer: CaseIterable {
        case never, notNow, always, once
    }

    static func decide(_ request: SitePermissionRequest, settings: SettingsStore, in window: NSWindow?) async -> Bool {
        switch settings.settings.sitePermissions.decide(request) {
        case .allow: return true
        case .deny: return false
        case .ask: break
        }
        let answers = answers(for: request)
        let response = await WispAlertCenter.run(alert(for: request), in: window)
        let answer = answers[response.action]
        if let site = request.site, answer == .always || answer == .never {
            settings.update { settings in
                for permission in request.permissions {
                    settings.sitePermissions.set(answer == .always ? .always : .never, for: permission, on: site)
                }
            }
        }
        return answer == .always || answer == .once
    }

    /// The buttons, in order. Where an answer can't be remembered there's only yes or no.
    static func answers(for request: SitePermissionRequest) -> [Answer] {
        request.canRemember ? Answer.allCases : [.notNow, .once]
    }

    static func alert(for request: SitePermissionRequest) -> WispAlert {
        var message = "Allow Once lasts until you leave the page."
        if let page = request.embeddedIn {
            message = page.isEmpty ? "It's inside another site's page, so \(Brand.name) asks every time."
                : "It's inside a page on \(page), so \(Brand.name) asks every time."
        } else if request.isPrivate {
            message = "Private windows don't remember your answer."
        } else if request.canRemember {
            message += " You can change Always and Never in Settings ▸ Privacy."
        }
        let actions: [WispAlert.Action] = answers(for: request).map { answer in
            switch answer {
            case .never: .init("Never")
            case .notNow: .init("Not Now", role: .cancel)
            case .always: .init("Always")
            case .once: .init("Allow Once", role: .primary)
            }
        }
        return WispAlert("Allow \(request.host) to use your \(SitePermission.phrase(request.permissions))?",
                         message: message, actions: actions)
    }
}
