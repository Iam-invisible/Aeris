import AppKit
import BrowserCore
import Observation
import SystemConfiguration

/// Proton VPN from inside Wisp: installs the app if it's missing, finds the VPN profile it saved in macOS, shows its
/// status as it changes, turns it on or off, and says where you connected.
///
/// Why this way: Proton VPN offers no API or link for connecting, but its app keeps a normal macOS VPN profile
/// (System Settings ▸ VPN). macOS's public SystemConfiguration API can start and stop any profile and report its
/// status, so Wisp never handles the user's Proton account, keys or servers, and needs no network extension of
/// its own. The VPN covers the whole Mac, not just Wisp. Made while the feature is on; it only listens (one
/// status callback from macOS), so it costs next to nothing until used.
@MainActor
@Observable
final class ProtonVPN {
    let provider = VPNProvider.proton
    private(set) var state: VPNState = .notInstalled
    /// Something worth saying after an action that didn't go as asked (shown in the VPN panel, the Tools menu
    /// row and Settings); cleared by the next action.
    private(set) var notice: String?
    /// Where sites see you while it's on (address, country, city); nil while off or not known yet.
    private(set) var location: VPNLocation?
    /// True when it's on but asking where you are didn't work (offline, or the services didn't answer).
    private(set) var locationFailed = false
    /// When it last connected, for "Connected for 12 min".
    private(set) var connectedAt: Date?
    /// Wisp installing the app, while it does (or how it ended).
    private(set) var install: VPNInstallStep?
    /// The card that animates in when it connects or turns off (see `VPNConnectionCard`); nil when nothing to say.
    private(set) var announcement: VPNAnnouncement?

    /// Whether to show the connection card (Settings ▸ Privacy ▸ VPN).
    @ObservationIgnored var announces: () -> Bool = { true }

    /// Shows a short note in the window in front.
    @ObservationIgnored var showNote: (String) -> Void = { _ in }

    @ObservationIgnored private var service: VPNService?
    @ObservationIgnored private var connection: SCNetworkConnection?
    @ObservationIgnored private var relay: StatusRelay?
    @ObservationIgnored private var appURL: URL?
    @ObservationIgnored private var stopWatch = VPNStopWatch()
    @ObservationIgnored private var activationObserver: NSObjectProtocol?
    @ObservationIgnored private var lastStatus: VPNStatus?
    /// What macOS last said, after smoothing (see `observe`). What's shown also counts the switch's request.
    @ObservationIgnored private var reported: VPNStatus = .off
    /// The request on its way to macOS (see `VPNSwitch`).
    @ObservationIgnored private var switcher = VPNSwitch()
    /// When macOS last reported a change or Wisp last sent a command: reads of the status just after can be stale.
    @ObservationIgnored private var lastHeardAt: Date?
    /// A starting or stopping report waiting out a short moment, in case it's a blip.
    @ObservationIgnored private var pendingReport: Task<Void, Never>?
    /// The next re-read of the status (shortly after each change, then each second while it's changing).
    @ObservationIgnored private var settleTask: Task<Void, Never>?
    /// The start was Wisp's own (at launch, for a private window): don't show a note if it fails.
    @ObservationIgnored private var startIsQuiet = false
    @ObservationIgnored private var announcementTask: Task<Void, Never>?
    @ObservationIgnored private var locationTask: Task<Void, Never>?

    /// Looks for the app and its profile, and listens for status changes. Looks again whenever Wisp comes to the
    /// front, so setting up Proton VPN in its app and coming back just works.
    func start() {
        refresh()
        guard activationObserver == nil else { return }
        activationObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
    }

    func stop() {
        if let activationObserver { NotificationCenter.default.removeObserver(activationObserver) }
        activationObserver = nil
        announcementTask?.cancel()
        locationTask?.cancel()
        pendingReport?.cancel()
        settleTask?.cancel()
        unschedule()
    }

    /// Reads the app and profile again (cheap: one Launch Services lookup and one read of the network settings).
    func refresh() {
        appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: provider.appBundleID)
        let found = VPNService.profile(for: provider, in: Self.systemVPNServices())
        if found?.id != service?.id {
            unschedule()
            service = found
            if let found { schedule(serviceID: found.id) }
        }
        if connection != nil, let status = readStatus() {
            observe(status, fromCallback: false)
        } else {
            if connection == nil { reported = .off }
            updateState()
        }
    }

    // MARK: Actions

    /// Turns the VPN on. Without a profile yet, opens the app (or the download page) unless `quietly`, which is
    /// for Wisp turning it on by itself (at launch, for a private window).
    func turnOn(quietly: Bool = false) {
        refresh()
        notice = nil
        guard connection != nil, state.canSwitch else {
            if !quietly { setUp() }
            return
        }
        startIsQuiet = quietly
        if let command = switcher.ask(on: true, status: reported) { send(command) } else { updateState() }
    }

    func turnOff() {
        notice = nil
        guard connection != nil else { return }
        if let command = switcher.ask(on: false, status: reported) { send(command) } else { updateState() }
    }

    /// Tells macOS to start or stop the profile.
    private func send(_ command: VPNSwitch.Command) {
        guard let connection else {
            switcher.failed()
            return updateState()
        }
        lastHeardAt = .now
        switch command {
        case .start:
            stopWatch.reset()
            if !SCNetworkConnectionStart(connection, nil, false) {
                switcher.failed()
                notice = "\(provider.name) didn't start. Sign in to \(provider.name) again, then try once more."
                if !startIsQuiet { showNote(notice!) }
            }
        case .stop:
            stopWatch.didAskToStop(at: .now)
            if !SCNetworkConnectionStop(connection, true) {
                switcher.failed()
                stopWatch.reset()
                keptOn()
            }
        }
        updateState()
        scheduleSettle(after: .milliseconds(500))
    }

    func setOn(_ on: Bool) { on ? turnOn() : turnOff() }

    /// The tool and menu's action: on if it's off, off if it's on, or the next setup step when there's nothing to
    /// switch yet.
    func toggle() {
        refresh()
        guard state.canSwitch else {
            setUp()
            return
        }
        state.isOnOrStarting ? turnOff() : turnOn()
    }

    /// The one step that's missing: install the app, or sign in to it once.
    func setUp() {
        switch state {
        case .notInstalled: installApp()
        case .needsSetup: openApp()
        case .status: break
        }
    }

    /// Installs Proton VPN from Proton's signed feed (see `ProtonVPNInstaller`), then opens it once to sign in:
    /// the one thing only Proton's app can do. After that Wisp switches it.
    func installApp() {
        if let install, install.isWorking { return }
        refresh()
        guard appURL == nil else {
            setUp()
            return
        }
        install = .finding
        notice = nil
        Task { [weak self] in
            do {
                let app = try await ProtonVPNInstaller.install { step in self?.install = step }
                guard let self else { return }
                self.refresh()
                self.showNote("\(self.provider.name) is installed. Sign in once and it's ready.")
                _ = try? await NSWorkspace.shared.openApplication(at: app, configuration: NSWorkspace.OpenConfiguration())
            } catch let failure as ProtonVPNInstaller.Failure {
                self?.install = .failed(failure.message)
            } catch {
                self?.install = .failed("Couldn't install Proton VPN. Try again in a moment.")
            }
        }
    }

    /// Installs the app when it's missing (the VPN tool was just picked in setup or the Mods store); otherwise
    /// does nothing, so it never opens another app by itself.
    func installIfMissing() {
        refresh()
        if state == .notInstalled { installApp() }
    }

    /// Opens Proton VPN: to sign in the first time, or to pick a country, a server or its kill switch.
    func openApp() {
        guard let appURL = appURL ?? NSWorkspace.shared.urlForApplication(withBundleIdentifier: provider.appBundleID)
        else { return installApp() }
        NSWorkspace.shared.openApplication(at: appURL, configuration: NSWorkspace.OpenConfiguration())
    }

    /// Asks where sites see you, if it's on and that isn't known yet (the VPN panel opening).
    func refreshLocationIfNeeded() {
        guard state.status == .on, location == nil, locationTask == nil else { return }
        fetchLocation(announcing: false)
    }

    func dismissAnnouncement() {
        announcementTask?.cancel()
        announcement = nil
    }

    // MARK: Status

    /// Shows macOS's status, with the switch's request on its way taken into account.
    private func updateState() {
        let next = VPNState.make(appInstalled: appURL != nil, hasProfile: service != nil,
                                 status: switcher.shown(reported))
        if next != state { state = next }
        // Signed in and ready (installed here or by hand): the install line has said all it needed to.
        if appURL != nil, service != nil, install?.isWorking == false { install = nil }
    }

    fileprivate func statusChanged(_ raw: Int) {
        observe(VPNStatus(systemStatus: raw), fromCallback: true)
    }

    /// A status from macOS's callback or from reading it. Two things it smooths over, both seen with Proton VPN:
    /// - Blips: a start sent while it's turning off reports "connecting" and "turning off" in the same instant, and
    ///   reconnects can flicker. Starting and turning off show after a short moment unless something replaces them;
    ///   on and off show at once.
    /// - Stale reads: the status macOS returns trails its callback by up to about 0.1 s. A read that soon after a
    ///   change is skipped; the re-read that follows every change settles it.
    private func observe(_ status: VPNStatus, fromCallback: Bool) {
        if !fromCallback, let lastHeardAt, Date.now.timeIntervalSince(lastHeardAt) < 0.5 {
            scheduleSettle(after: .milliseconds(500))
            return
        }
        if fromCallback { lastHeardAt = .now }
        pendingReport?.cancel()
        pendingReport = nil
        if status == .connecting || status == .disconnecting {
            pendingReport = Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(150))
                guard !Task.isCancelled, let self else { return }
                self.pendingReport = nil
                self.apply(status)
            }
        } else {
            apply(status)
        }
        scheduleSettle(after: .milliseconds(500))
    }

    private func apply(_ status: VPNStatus) {
        let changed = status != reported
        reported = status
        if let command = switcher.statusChanged(to: status) { send(command) }
        updateState()
        guard changed || lastStatus == nil else { return }
        if stopWatch.cameBack(status, at: .now) { keptOn() }
        if status == .on { notice = nil }
        noteTransition(to: status)
    }

    /// Reads the status again after `delay`, and keeps reading once a second while it's changing or a request is on
    /// its way, so what Wisp shows always ends up matching macOS even if a callback never comes.
    private func scheduleSettle(after delay: Duration) {
        settleTask?.cancel()
        settleTask = Task { [weak self] in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled, let self else { return }
            self.settleTask = nil
            guard self.connection != nil, let status = self.readStatus() else { return }
            // A request macOS hasn't answered in a few seconds ends on what macOS says.
            let unanswered = self.switcher.isWaiting && Date.now.timeIntervalSince(self.lastHeardAt ?? .distantPast) > 3
            if self.pendingReport == nil, status != self.reported || unanswered { self.apply(status) }
            let shown = self.switcher.shown(self.reported)
            if shown == .connecting || shown == .disconnecting || self.switcher.isWaiting {
                self.scheduleSettle(after: .seconds(1))
            }
        }
    }

    /// macOS's status for the profile. If macOS no longer knows the connection (Proton VPN saved its profile again),
    /// listens afresh once; nil when there's still nothing to read.
    private func readStatus() -> VPNStatus? {
        guard let connection else { return nil }
        var raw = Int(SCNetworkConnectionGetStatus(connection).rawValue)
        if raw == Int(SCNetworkConnectionStatus.invalid.rawValue), let service {
            unschedule()
            schedule(serviceID: service.id)
            guard let fresh = self.connection else { return nil }
            raw = Int(SCNetworkConnectionGetStatus(fresh).rawValue)
            if raw == Int(SCNetworkConnectionStatus.invalid.rawValue) { return nil }
        }
        return VPNStatus(systemStatus: raw)
    }

    /// Connecting, connected and off, each once: the card, the time it connected, and where it connected.
    private func noteTransition(to status: VPNStatus) {
        let previous = lastStatus
        lastStatus = status
        guard let previous, previous != status else {
            // First look (launch, or the profile just appeared): remember when it's already on, announce nothing.
            if previous == nil, status == .on, connectedAt == nil { connectedAt = .now }
            return
        }
        switch status {
        case .connecting:
            announce(.connecting)
        case .on:
            connectedAt = .now
            location = nil
            announce(.connected)
            fetchLocation(announcing: true)
        case .off:
            connectedAt = nil
            location = nil
            locationFailed = false
            locationTask?.cancel()
            locationTask = nil
            // Not when a start is already on its way (turned back on while it was turning off): it's about to connect.
            if previous == .on || previous == .disconnecting, !switcher.isWaiting {
                announce(.disconnected)
            } else if !switcher.isWaiting {
                dismissAnnouncement()
            }
        case .disconnecting:
            break
        }
    }

    /// Proton VPN's profile can reconnect by itself ("on demand", or its kill switch) when Proton's app connected it.
    /// Only Proton's app can change that, so Wisp says why it's still on instead of opening anything.
    private func keptOn() {
        notice = "\(provider.name) turned itself back on: its kill switch or always-on is set. Turn that off in \(provider.name)'s settings."
        showNote(notice!)
    }

    // MARK: The connection card

    private func announce(_ announcement: VPNAnnouncement) {
        announcementTask?.cancel()
        guard announces() else {
            self.announcement = nil
            return
        }
        self.announcement = announcement
        // Connecting stays until it's connected (or gives up); the others fade on their own.
        let seconds: Double = switch announcement {
        case .connecting: 30
        case .connected: 7
        case .disconnected: 3
        }
        announcementTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled else { return }
            self?.announcement = nil
        }
    }

    // MARK: Where you are

    /// Asks where sites see you, a moment after connecting so the new route is up. Only while it's on, so the
    /// services only see the VPN server's address (see `VPNLocation`).
    private func fetchLocation(announcing: Bool) {
        locationTask?.cancel()
        locationFailed = false
        locationTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(700))
            var found: VPNLocation?
            for attempt in 0..<3 where found == nil && !Task.isCancelled {
                if attempt > 0 { try? await Task.sleep(for: .seconds(1.5)) }
                found = await Self.lookUpLocation()
            }
            guard !Task.isCancelled, let self else { return }
            self.locationTask = nil
            guard self.state.status == .on else { return }
            guard let found else {
                self.locationFailed = true
                return
            }
            self.location = found
            if announcing, self.announcement == .connected { self.announce(.connected) } // a full stay with the place shown
        }
    }

    private static func lookUpLocation() async -> VPNLocation? {
        let session = URLSession(configuration: .ephemeral)
        defer { session.finishTasksAndInvalidate() }
        func get(_ url: URL) async -> Data? {
            var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 6)
            request.httpShouldHandleCookies = false
            guard let (data, response) = try? await session.data(for: request),
                  (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
            return data
        }
        if let data = await get(VPNLocation.ipInfoURL), let location = VPNLocation.parseIPInfo(data) { return location }
        if let data = await get(VPNLocation.cloudflareTraceURL) { return VPNLocation.parseCloudflareTrace(data) }
        return nil
    }

    // MARK: SystemConfiguration

    /// Every VPN profile in macOS's network settings, with the app that made it.
    private static func systemVPNServices() -> [VPNService] {
        guard let prefs = SCPreferencesCreate(nil, Brand.name as CFString, nil),
              let services = SCNetworkServiceCopyAll(prefs) as? [SCNetworkService] else { return [] }
        return services.compactMap { service in
            guard let interface = SCNetworkServiceGetInterface(service),
                  let type = SCNetworkInterfaceGetInterfaceType(interface) as String?,
                  type == "VPN" || type == kSCNetworkInterfaceTypeIPSec as String,
                  let id = SCNetworkServiceGetServiceID(service) as String? else { return nil }
            let path = "/\(kSCPrefNetworkServices as String)/\(id)/\(kSCEntNetInterface as String)"
            let entity = SCPreferencesPathGetValue(prefs, path as CFString) as? [String: Any]
            return VPNService(id: id, name: SCNetworkServiceGetName(service) as String? ?? "",
                              providerID: entity?[kSCPropNetInterfaceSubType as String] as? String,
                              isEnabled: SCNetworkServiceGetEnabled(service))
        }
    }

    private func schedule(serviceID: String) {
        let relay = StatusRelay(owner: self)
        var context = SCNetworkConnectionContext(
            version: 0, info: Unmanaged.passUnretained(relay).toOpaque(),
            retain: { info in UnsafeRawPointer(Unmanaged<StatusRelay>.fromOpaque(info).retain().toOpaque()) },
            release: { info in Unmanaged<StatusRelay>.fromOpaque(info).release() },
            copyDescription: nil)
        let callout: SCNetworkConnectionCallBack = { _, status, info in
            guard let info else { return }
            let raw = Int(status.rawValue)
            // Delivered on the main queue (`SCNetworkConnectionSetDispatchQueue` below).
            MainActor.assumeIsolated {
                Unmanaged<StatusRelay>.fromOpaque(info).takeUnretainedValue().owner?.statusChanged(raw)
            }
        }
        guard let connection = SCNetworkConnectionCreateWithServiceID(nil, serviceID as CFString, callout, &context)
        else { return }
        SCNetworkConnectionSetDispatchQueue(connection, .main)
        self.connection = connection
        self.relay = relay
    }

    private func unschedule() {
        if let connection { SCNetworkConnectionSetDispatchQueue(connection, nil) }
        connection = nil
        relay = nil
    }
}

/// What macOS's status callback holds on to: a weak way back to `ProtonVPN`, so the callback never keeps it alive
/// or reaches a freed one. macOS retains and releases it through the context's callbacks.
@MainActor
private final class StatusRelay {
    weak var owner: ProtonVPN?

    init(owner: ProtonVPN) {
        self.owner = owner
    }
}

/// What the connection card says.
enum VPNAnnouncement: Equatable {
    case connecting, connected, disconnected
}
