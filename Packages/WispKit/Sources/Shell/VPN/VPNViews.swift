import BrowserCore
import DesignSystem
import SwiftUI

/// The VPN's colors. Green on and red off are the point here (the user asked to see it at a glance), so this is one
/// of the few places in Wisp's ink chrome with color: it means something.
extension VPNIndicator {
    var color: Color {
        switch self {
        case .on: Color(red: 0.18, green: 0.72, blue: 0.38)
        case .off: Color(red: 0.89, green: 0.26, blue: 0.24)
        case .changing: Color(red: 0.96, green: 0.65, blue: 0.14)
        case .unavailable: Color.secondary
        }
    }

    var symbol: String {
        switch self {
        case .on: "checkmark.shield.fill"
        case .off: "shield.slash.fill"
        case .changing: "shield.lefthalf.filled"
        case .unavailable: "shield"
        }
    }
}

// MARK: - The button

/// The VPN in the sidebar's bottom row (or the compact tab bar): a shield that's green while Proton VPN is on and red
/// while it's off. A click opens the VPN panel. Shown while the VPN tool is installed.
struct VPNButton: View {
    let model: BrowserWindowModel
    /// The compact tab bar opens its panel downward.
    var placement: WispPopoverPlacement = .above
    @State private var showsPanel = false
    @State private var hovering = false
    @Environment(\.wispMotion) private var motion

    var body: some View {
        if model.isEnabled(.vpn), let vpn = model.vpn {
            let state = vpn.state
            let indicator = state.indicator
            Button { showsPanel.toggle() } label: {
                Image(systemName: indicator.symbol)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(indicator.color)
                    .symbolEffect(.pulse, options: .repeating, isActive: indicator == .changing && motion.allowsAmbientMotion)
                    .contentTransition(.symbolEffect(.replace))
                    .frame(width: 26, height: 24)
                    .background(RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(Color.primary.opacity(hovering || showsPanel ? 0.09 : 0)))
                    .contentShape(Rectangle())
                    .animation(motion.animation, value: indicator)
            }
            .buttonStyle(.plain)
            .onHover { hovering = $0 }
            .wispHelp(state.help(for: vpn.provider))
            .accessibilityLabel("VPN")
            .accessibilityValue(state.help(for: vpn.provider))
            .wispPopover(isPresented: $showsPanel, placement: placement) {
                VPNPanel(vpn: vpn) {
                    showsPanel = false
                    model.showAppPage(.settings, pane: .privacy)
                }
            }
        }
    }
}

// MARK: - The panel

/// Everything about the VPN in one card: its switch, where you are while it's on, and installing or signing in when
/// it isn't ready yet.
struct VPNPanel: View {
    let vpn: ProtonVPN
    let openSettings: () -> Void
    @Environment(\.wispMotion) private var motion

    var body: some View {
        let state = vpn.state
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 11) {
                VPNShieldBadge(indicator: state.indicator, size: 34)
                VStack(alignment: .leading, spacing: 2) {
                    Text(vpn.provider.name).font(.system(size: 13, weight: .semibold))
                    Text(state.detail(for: vpn.provider))
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                if state.canSwitch {
                    WispSwitch(vpn.provider.name, isOn: Binding(get: { state.isOnOrStarting }, set: vpn.setOn))
                }
            }

            content(state)

            if let notice = vpn.notice {
                Text(notice)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            WispDivider()

            HStack {
                if state.canSwitch {
                    Button("Choose a country…") { vpn.openApp() }
                        .buttonStyle(.wispText)
                        .font(.system(size: 12))
                        .wispHelp("Countries and servers are picked in \(vpn.provider.name)")
                }
                Spacer()
                Button("VPN settings…", action: openSettings)
                    .buttonStyle(.wispText)
                    .font(.system(size: 12))
            }
        }
        .padding(14)
        .frame(width: 292)
        .animation(motion.animation, value: state)
        .animation(motion.animation, value: vpn.location)
        .onAppear {
            vpn.refresh()
            vpn.refreshLocationIfNeeded()
        }
    }

    @ViewBuilder
    private func content(_ state: VPNState) -> some View {
        if let install = vpn.install, state == .notInstalled || install.isWorking || install == .installed {
            VPNInstallProgress(step: install) { vpn.installApp() }
        } else {
            switch state {
            case .notInstalled:
                setUpCard("\(Brand.name) downloads Proton VPN from Proton, checks its signature and installs it. Then you sign in once, and switch it from here.",
                          button: "Install Proton VPN") { vpn.installApp() }
            case .needsSetup:
                setUpCard("Sign in to Proton VPN once (it's free). After that \(Brand.name) turns it on and off for you, right here.",
                          button: "Sign in to Proton VPN") { vpn.openApp() }
            case .status(.on):
                VPNLocationRows(vpn: vpn)
            case .status:
                EmptyView()
            }
        }
    }

    private func setUpCard(_ text: String, button: String, action: @escaping () -> Void) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(text)
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Button(button, action: action)
                .buttonStyle(.wispPrimary)
                .controlSize(.small)
        }
    }
}

/// Where you are while it's on: the place with its flag, the address sites see, the network and how long it's been on.
private struct VPNLocationRows: View {
    let vpn: ProtonVPN

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let location = vpn.location {
                HStack(spacing: 8) {
                    Text(location.flag).font(.system(size: 20))
                    Text(location.placeName()).font(.system(size: 14, weight: .semibold))
                }
                .transition(.opacity.combined(with: .move(edge: .bottom)))
                row("Address", location.ip)
                if let network = location.network { row("Network", network) }
            } else if vpn.locationFailed {
                Text("Couldn't tell where you are right now").font(.system(size: 12)).foregroundStyle(.secondary)
            } else {
                HStack(spacing: 6) {
                    ProgressView().controlSize(.mini)
                    Text("Finding where you are…").font(.system(size: 12)).foregroundStyle(.secondary)
                }
            }
            if let since = vpn.connectedAt {
                LabeledRow(title: "Connected") {
                    Text(since, style: .relative).monospacedDigit()
                }
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.primary.opacity(0.045)))
    }

    private func row(_ title: String, _ value: String) -> some View {
        LabeledRow(title: title) { Text(value).textSelection(.enabled) }
    }
}

private struct LabeledRow<Value: View>: View {
    let title: String
    @ViewBuilder let value: () -> Value

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).foregroundStyle(.secondary)
            Spacer(minLength: 8)
            value().lineLimit(1).truncationMode(.middle)
        }
        .font(.system(size: 11.5))
    }
}

/// Wisp installing Proton VPN: the step, a bar while downloading, and Try again if it failed.
private struct VPNInstallProgress: View {
    let step: VPNInstallStep
    let retry: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 6) {
                if step.isWorking { ProgressView().controlSize(.mini) }
                Text(step.title)
                    .font(.system(size: 12))
                    .foregroundStyle(isFailure ? AnyShapeStyle(VPNIndicator.off.color) : AnyShapeStyle(.secondary))
                    .fixedSize(horizontal: false, vertical: true)
            }
            if case .downloading(let fraction, _) = step {
                ProgressView(value: fraction).progressViewStyle(.linear).tint(WispPalette.accent)
                if let detail = step.detail {
                    Text(detail).font(.system(size: 11)).foregroundStyle(.tertiary).monospacedDigit()
                }
            }
            if isFailure {
                Button("Try again", action: retry).buttonStyle(.wispText).font(.system(size: 12))
            }
        }
    }

    private var isFailure: Bool {
        if case .failed = step { return true }
        return false
    }
}

/// The shield in a soft colored circle, for the panel and the connection card.
struct VPNShieldBadge: View {
    let indicator: VPNIndicator
    var size: CGFloat = 34

    var body: some View {
        Image(systemName: indicator.symbol)
            .font(.system(size: size * 0.48, weight: .semibold))
            .foregroundStyle(indicator.color)
            .contentTransition(.symbolEffect(.replace))
            .frame(width: size, height: size)
            .background(Circle().fill(indicator.color.opacity(0.14)))
            .overlay(Circle().strokeBorder(indicator.color.opacity(0.35), lineWidth: 1))
    }
}

// MARK: - The connection card

/// The card that slides down from the top of the window when the VPN connects: rings pulse out of the shield while it
/// connects, then it turns green with a burst and says where you are (flag, city and country, address, network) as
/// soon as that's known. It goes red for a moment when the VPN turns off. Only in the window in front.
struct VPNConnectionCard: View {
    let model: BrowserWindowModel
    @Environment(\.controlActiveState) private var activeState
    @Environment(\.wispMotion) private var motion

    var body: some View {
        ZStack {
            if activeState == .key, model.isEnabled(.vpn), let vpn = model.vpn, let announcement = vpn.announcement {
                card(vpn, announcement)
                    .transition(.move(edge: .top).combined(with: .opacity).combined(with: .scale(scale: 0.92, anchor: .top)))
            }
        }
        .animation(motion.expressive, value: model.vpn?.announcement)
        .padding(.top, 14)
        .frame(maxWidth: .infinity, alignment: .top)
    }

    private func card(_ vpn: ProtonVPN, _ announcement: VPNAnnouncement) -> some View {
        let indicator: VPNIndicator = switch announcement {
        case .connecting: .changing
        case .connected: .on
        case .disconnected: .off
        }
        return HStack(spacing: 12) {
            VPNPulse(indicator: indicator, isConnecting: announcement == .connecting)
            VStack(alignment: .leading, spacing: 3) {
                Text(title(announcement, vpn)).font(.system(size: 13.5, weight: .semibold))
                subtitle(announcement, vpn)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
            }
            .animation(motion.animation, value: vpn.location)
            Spacer(minLength: 6)
            Button { vpn.dismissAnnouncement() } label: {
                Image(systemName: "xmark").font(.system(size: 9, weight: .bold)).foregroundStyle(.tertiary)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Close")
        }
        .padding(.leading, 12)
        .padding(.trailing, 14)
        .padding(.vertical, 11)
        .frame(width: 330)
        .wispSurface(cornerRadius: 16)
        .accessibilityElement(children: .combine)
        .onTapGesture { vpn.dismissAnnouncement() }
    }

    private func title(_ announcement: VPNAnnouncement, _ vpn: ProtonVPN) -> String {
        switch announcement {
        case .connecting: "Connecting to \(vpn.provider.name)…"
        case .connected:
            if let location = vpn.location { "Connected · \(location.flag) \(location.placeName())" } else { "Connected" }
        case .disconnected: "VPN is off"
        }
    }

    @ViewBuilder
    private func subtitle(_ announcement: VPNAnnouncement, _ vpn: ProtonVPN) -> some View {
        switch announcement {
        case .connecting: Text("Securing your connection")
        case .connected:
            if let location = vpn.location {
                Text([location.ip, location.network].compactMap { $0 }.joined(separator: " · "))
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
            } else {
                Text(vpn.locationFailed ? "Your connection is private" : "Finding where you are…")
            }
        case .disconnected: Text("Sites see your real location again")
        }
    }
}

/// The card's shield: amber with rings rippling out while it connects; green with one burst and a check once it's
/// on; red when it's off. With motion off (or Reduce Motion) it's the still shield.
private struct VPNPulse: View {
    let indicator: VPNIndicator
    let isConnecting: Bool
    @State private var burst = false
    @Environment(\.wispMotion) private var motion

    var body: some View {
        ZStack {
            if isConnecting, motion.allowsAmbientMotion {
                TimelineView(.animation) { context in
                    let t = context.date.timeIntervalSinceReferenceDate
                    ZStack {
                        ForEach(0..<3, id: \.self) { ring in
                            let phase = (t / 1.6 + Double(ring) / 3).truncatingRemainder(dividingBy: 1)
                            Circle()
                                .stroke(indicator.color.opacity(0.55 * (1 - phase)), lineWidth: 1.5)
                                .scaleEffect(0.6 + phase * 0.9)
                        }
                    }
                }
            }
            Circle()
                .stroke(indicator.color.opacity(burst ? 0 : 0.6), lineWidth: 2)
                .scaleEffect(burst ? 1.7 : 0.8)
            VPNShieldBadge(indicator: indicator, size: 36)
        }
        .frame(width: 44, height: 44)
        .onChange(of: indicator) { _, new in
            guard new == .on, motion.allowsAmbientMotion else { return }
            burst = false
            withAnimation(.easeOut(duration: 0.7)) { burst = true }
        }
        .onAppear { burst = true }
    }
}

// MARK: - Tools menu and Settings

/// The Tools menu's VPN row: a green or red dot, the status, and the switch (or the step that's missing).
struct VPNQuickRow: View {
    let vpn: ProtonVPN

    var body: some View {
        let state = vpn.state
        HStack(spacing: 8) {
            Image(systemName: state.indicator.symbol)
                .font(.system(size: 11))
                .foregroundStyle(state.indicator.color)
                .frame(width: 16)
            VStack(alignment: .leading, spacing: 1) {
                Text(vpn.provider.name).font(.system(size: 12.5)).lineLimit(1)
                Text(vpn.install?.title ?? vpn.notice ?? state.detail(for: vpn.provider))
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            if vpn.install?.isWorking == true {
                ProgressView().controlSize(.mini)
            } else if let setup = state.setupTitle(for: vpn.provider) {
                Button(setup) { vpn.setUp() }
                    .buttonStyle(.wispText)
                    .font(.system(size: 12))
            } else {
                WispSwitch(vpn.provider.name, isOn: Binding(get: { state.isOnOrStarting }, set: vpn.setOn))
            }
        }
        .padding(.vertical, 5)
        .onAppear { vpn.refresh() }
    }
}

/// Settings ▸ Privacy ▸ VPN: the tool's switch, the VPN's own switch, and when Wisp turns it on.
struct VPNSettingsSection: View {
    let settings: SettingsStore
    let vpn: () -> ProtonVPN?

    var body: some View {
        Section {
            FeatureToggle(settings: settings, feature: .vpn)
            if settings.settings.isEnabled(.vpn), let vpn = vpn() {
                VPNStatusRow(vpn: vpn)
                if vpn.state.canSwitch {
                    Toggle("Turn on when \(Brand.name) opens", isOn: settings.binding(\.vpn.connectsOnLaunch))
                    Toggle("Turn on when I open a private window", isOn: settings.binding(\.vpn.connectsForPrivateWindows))
                    Toggle("Show where I connected", isOn: settings.binding(\.vpn.showsConnectionCard))
                }
            }
        } header: {
            Text("VPN")
        } footer: {
            Text("\(Brand.name) installs Proton VPN for you and switches it from the shield at the bottom of the sidebar. It covers your whole Mac, not only \(Brand.name), and \(Brand.name) never turns it off by itself. Countries, servers and the kill switch are in Proton VPN.")
        }
    }
}

/// The VPN's status with its switch, or the button for the step that's missing.
private struct VPNStatusRow: View {
    let vpn: ProtonVPN

    var body: some View {
        let state = vpn.state
        LabeledContent {
            HStack(spacing: 10) {
                if vpn.install?.isWorking == true {
                    ProgressView().controlSize(.small)
                } else if let setup = state.setupTitle(for: vpn.provider) {
                    Button(setup == "Install" ? "Install Proton VPN" : "Sign in to Proton VPN") { vpn.setUp() }
                } else {
                    Button("Choose a country…") { vpn.openApp() }
                        .buttonStyle(.wispText)
                    WispSwitch(vpn.provider.name, isOn: Binding(get: { state.isOnOrStarting }, set: vpn.setOn))
                }
            }
        } label: {
            HStack(spacing: 6) {
                Circle().fill(state.indicator.color).frame(width: 7, height: 7)
                Text(state.isOnOrStarting ? "VPN is on" : "VPN")
            }
            Text(vpn.install?.title ?? vpn.notice ?? state.detail(for: vpn.provider))
        }
        .onAppear { vpn.refresh() }
    }
}
