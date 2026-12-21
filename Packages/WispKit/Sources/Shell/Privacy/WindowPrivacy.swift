import AppKit
import BrowserCore
import DesignSystem
import WebKit

/// Lives only as long as its window. No polling when there are no timed grants.
@MainActor @Observable
final class WindowPrivacy {
    @ObservationIgnored weak var model: BrowserWindowModel?
    @ObservationIgnored private var alarm: Task<Void, Never>?
    private(set) var session = PrivacySession()
    private var documents: [UUID: UUID] = [:]
    private var lastAlert = Date.distantPast

    init(_ model: BrowserWindowModel) { self.model = model }

    func clear(extensions: Bool) { session.clear(extensions: extensions) }

    func clipboard(_ host: String, operation: String) {
        guard let model, model.settings.settings.privacy.clipboardAlerts else { return }
        if model.settings.settings.privacy.receipts {
            session.record(host, "Clipboard " + operation, "Requested")
        }
        guard Date.now.timeIntervalSince(lastAlert) >= 2 else { return }
        lastAlert = .now
        model.showPageToolNote("\(host) requested clipboard \(operation)")
    }

    func extensionEvent(_ name: String, host: String, action: String) {
        session.record(host, name, action, extensionEvent: true)
    }

    func decide(_ request: SitePermissionRequest, in web: WKWebView, tab: UUID) async -> Bool {
        guard let model else { return false }
        let settings = model.settings
        let saved = settings.settings.sitePermissions
        func result(_ allowed: Bool, _ label: String) -> Bool {
            if settings.settings.privacy.receipts {
                session.record(request.host, SitePermission.phrase(request.permissions).capitalized, label)
            }
            return allowed
        }
        let url = web.url
        let document = documents[tab, default: UUID()]
        documents[tab] = document
        func current() -> Bool {
            self.model === model && documents[tab] == document && model.liveWebView(for: tab) === web && web.url == url
        }
        if saved.decide(request) == .deny { return result(false, "Blocked") }
        if !request.canRemember || request.site != SitePermissions.site(for: web.url) {
            guard !request.canRemember else { return result(false, "Page changed") }
            let yes = await SitePermissionPrompt.decide(request, settings: settings, in: web.window)
            let valid = yes && current() && settings.settings.sitePermissions.decide(request) != .deny
            return result(valid, valid ? "Allowed once" : "Declined")
        }
        guard let site = request.site else { return false }
        if saved.decide(request) == .allow { return result(true, "Always allowed") }
        if session.covers(request, tab: tab, saved: saved) { return result(true, "Timed access") }

        let durations = ["Once", "5 minutes", "15 minutes", "1 hour", "Always"]
        var message = "Timed access applies only in this tab. End it early in View → Privacy Center."
        if request.permissions.contains(.location) {
            message += " Ending timed location access reloads this page. Save edits first."
        }
        var alert = WispAlert("Allow \(request.host) to use your \(SitePermission.phrase(request.permissions))?",
                              message: message, actions: [.init("Never"), .init("Not Now", role: .cancel),
                                                          .init("Allow", role: .primary)])
        alert.choices = (durations, 0)
        let response = await WispAlertCenter.run(alert, in: web.window)
        guard current(), settings.settings.sitePermissions.decide(request) != .deny else {
            return result(false, "Cancelled")
        }
        let allow = response.action == 2
        if response.action == 0 || (allow && response.choice == 4) {
            settings.update { settings in
                for permission in request.permissions {
                    settings.sitePermissions.set(allow ? .always : .never, for: permission, on: site)
                }
            }
            if !allow {
                for permission in request.permissions { SitePermissionCapture.stop(permission, on: site) }
            }
            return result(allow, allow ? "Always allowed" : "Blocked")
        }
        guard allow else { return result(false, "Declined") }
        if (1...3).contains(response.choice) {
            let seconds = [0.0, 300, 900, 3600][response.choice]
            session.allow(request, tab: tab, until: Date.now.addingTimeInterval(seconds),
                          saved: settings.settings.sitePermissions)
            schedule()
        }
        return result(true, "Allowed · " + durations[response.choice])
    }

    private func schedule() {
        alarm?.cancel()
        alarm = nil
        guard let end = session.grants.map(\.expires).min() else { return }
        alarm = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(max(0, end.timeIntervalSinceNow))) } catch { return }
            self?.expire()
        }
    }

    func expire() {
        let now = Date.now
        for grant in session.grants where grant.expires <= now { revoke(grant) }
        schedule()
    }

    func revoke(_ grant: TimedPermission) {
        session.remove { $0.id == grant.id }
        schedule()
        guard let web = model?.liveWebView(for: grant.tab), SitePermissions.site(for: web.url) == grant.site else { return }
        switch grant.permission {
        case .camera: web.setCameraCaptureState(.none)
        case .microphone: web.setMicrophoneCaptureState(.none)
        case .location: web.reload()
        }
    }

    func committed(tab: UUID, url: URL?) {
        documents[tab] = nil
        guard session.grants.contains(where: { $0.tab == tab && $0.site != SitePermissions.site(for: url) }) else { return }
        forget(tab: tab)
    }

    func endAccess(tab: UUID) {
        for grant in session.grants where grant.tab == tab { revoke(grant) }
        documents[tab] = nil
    }

    func forget(tab: UUID) {
        documents[tab] = nil
        guard session.grants.contains(where: { $0.tab == tab }) else { return }
        session.remove { $0.tab == tab }
        schedule()
    }

    func close() {
        alarm?.cancel()
        documents.removeAll()
        session = PrivacySession()
        model = nil
    }
}

extension BrowserWindowModel {
    var privacy: WindowPrivacy {
        if let privacyStorage { return privacyStorage }
        let state = WindowPrivacy(self)
        privacyStorage = state
        return state
    }

    func isProtected(_ url: URL?) -> Bool { settings.settings.privacy.protects(url) }

    func logExtension(_ context: WKWebExtensionContext, url: URL?, action: String) {
        guard settings.settings.privacy.logsExtensions, !isDisposable, let host = url?.host else { return }
        privacy.extensionEvent(context.webExtension.displayName ?? "Extension", host: host, action: action)
    }
}
