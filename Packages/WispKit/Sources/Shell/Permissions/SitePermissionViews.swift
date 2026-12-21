import BrowserCore
import DesignSystem
import SwiftUI
import WebKit

extension SitePermission {
    var symbol: String {
        switch self {
        case .camera: "video"
        case .microphone: "mic"
        case .location: "location"
        }
    }
}

/// In the Shields panel: what this site has asked for, or was answered before. Nothing at all for the many sites
/// that never ask.
struct SitePermissionRows: View {
    let model: BrowserWindowModel
    let tab: BrowserTab

    var body: some View {
        let site = model.isPrivate ? nil : SitePermissions.site(for: tab.url)
        if let site {
            let saved = model.settings.settings.sitePermissions
            let shown = SitePermission.allCases.filter {
                tab.askedPermissions.contains($0) || saved.choice(for: $0, on: site) != .ask
            }
            if !shown.isEmpty {
                WispDivider()
                VStack(spacing: 8) {
                    ForEach(shown, id: \.self) { permission in
                        HStack(spacing: 8) {
                            Image(systemName: permission.symbol)
                                .foregroundStyle(.secondary)
                                .frame(width: 18)
                                .accessibilityHidden(true)
                            Text(permission.displayName)
                            Spacer(minLength: 8)
                            SitePermissionPicker(settings: model.settings, site: site, permission: permission)
                        }
                        .font(.system(size: 12))
                    }
                }
            }
        }
    }
}

/// Ask, Always or Never for one site and one permission.
struct SitePermissionPicker: View {
    let settings: SettingsStore
    let site: String
    let permission: SitePermission

    var body: some View {
        let choice = Binding(
            get: { settings.settings.sitePermissions.choice(for: permission, on: site) },
            set: { new in
                settings.update { $0.sitePermissions.set(new, for: permission, on: site) }
                if new == .never { SitePermissionCapture.stop(permission, on: site) }
            })
        WispMenuPicker("\(permission.displayName) for \(site)", selection: choice,
                       options: SitePermissionChoice.allCases, layout: .compact) { $0.displayName }
    }
}

/// Never also means now: it switches off a camera or microphone the site is already using, in every window.
@MainActor
enum SitePermissionCapture {
    static func stop(_ permission: SitePermission, on site: String) {
        for model in Conveniences.shared.windows() {
            for tab in model.allTabs where SitePermissions.site(for: tab.url) == site {
                guard let webView = model.liveWebView(for: tab.id) else { continue }
                switch permission {
                case .camera: webView.setCameraCaptureState(.none)
                case .microphone: webView.setMicrophoneCaptureState(.none)
                // WebKit can't take back a location it's already giving; the site is refused when it next asks.
                case .location: break
                }
            }
        }
    }
}

/// Settings ▸ Privacy ▸ Site permissions: every site answered Always or Never.
struct SitePermissionsSection: View {
    let settings: SettingsStore

    var body: some View {
        let entries = settings.settings.sitePermissions.entries
        Section {
            if entries.isEmpty {
                Text("No sites yet").foregroundStyle(.secondary)
            }
            ForEach(entries) { entry in
                HStack(spacing: 10) {
                    Image(systemName: entry.permission.symbol)
                        .foregroundStyle(.secondary)
                        .frame(width: 18)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(entry.site).lineLimit(1).truncationMode(.middle)
                        Text(entry.permission.displayName).font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 8)
                    SitePermissionPicker(settings: settings, site: entry.site, permission: entry.permission)
                }
            }
            if !entries.isEmpty {
                Button("Forget All") { settings.update { $0.sitePermissions.removeAll() } }
            }
        } header: {
            Text("Site permissions")
        } footer: {
            Text("Sites ask before they use your camera, microphone or location. The ones you answer Always or Never are kept here; choose Ask to forget one. Private windows never use Always.")
        }
    }
}
