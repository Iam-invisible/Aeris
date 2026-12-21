import BrowserCore
import DesignSystem
import SwiftUI

/// The controls for whichever setup step is showing. Every control writes straight to settings.
struct OnboardingStepContent: View {
    let model: OnboardingModel
    let theme: WispTheme

    var body: some View {
        let settings = model.settings
        switch model.step {
        case .welcome:
            EmptyView()
        case .importing:
            BrowserImportView(importer: model.importer)
        case .places:
            PlacesStep(settings: settings)
        case .layout:
            LayoutPicker(selection: Binding(get: { settings.settings.layout }, set: { layout in
                withMotion(settings.settings.motion) { settings.update { $0.layout = layout } }
            }), theme: theme, cardWidth: 86)
        case .look:
            LookStep(settings: settings, theme: theme)
        case .motion:
            MotionStep(settings: settings, theme: theme)
        case .spaces:
            SpacesStep(settings: settings, deleteSpace: model.deleteSpace)
        case .privacy:
            PrivacyStep(settings: settings)
        case .performance:
            PerformanceStep(settings: settings)
        case .search:
            SearchStep(settings: settings)
        case .tools:
            ToolsStep(settings: settings)
        case .extensions:
            ExtensionsStep(model: model)
        case .passwords:
            PasswordsStep(settings: settings, passwords: model.passwords)
        case .shortcuts:
            ShortcutsStep(settings: settings, theme: theme)
        case .panic:
            PanicStep(settings: settings)
        case .defaultBrowser:
            DefaultBrowserStep(settings: settings)
        case .tour:
            TourStep(shortcuts: settings.shortcuts)
        }
    }
}

/// A titled group of controls inside a setup step.
struct SetupGroup<Content: View>: View {
    let title: String
    var footnote: String?
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.system(size: 13, weight: .semibold))
            content
            if let footnote {
                Text(footnote)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
