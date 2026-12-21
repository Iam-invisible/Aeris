import AppKit
import BrowserCore
import DesignSystem
import SwiftUI

/// The welcome screen and setup, in a window of its own that's shown on first launch (and from Settings).
@MainActor
final class OnboardingWindowController: NSWindowController, NSWindowDelegate {
    private let model: OnboardingModel

    private let intro: IntroOverlayController?
    private var finishing = false

    init(model: OnboardingModel, introScreen: NSScreen? = nil) {
        self.model = model
        if let introScreen {
            model.waitsForIntro = true
            let flight = IntroOverlayController(screen: introScreen, model: model)
            intro = flight
            super.init(window: flight.window)
            flight.window.delegate = self
            return
        }
        intro = nil
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 880, height: 600),
                              styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false)
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false
        window.title = "Welcome to \(Brand.name)"
        window.contentView = NSHostingView(rootView: OnboardingView(model: model))
        window.center()
        super.init(window: window)
        window.delegate = self
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    /// Keep the sky in front until the browser can take over. Repeated finish events are harmless.
    func finish(reveal: @escaping (CloudReveal?) -> Void) {
        guard !finishing else { return }
        finishing = true
        if let intro {
            intro.depart(reveal: reveal)
        } else {
            close()
            reveal(nil)
        }
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        guard let intro else { return true }
        if !intro.skip() { model.finish(true) }
        return false
    }

    func windowWillClose(_ notification: Notification) {
        if !finishing { model.finish(true) }
    }
}

/// The frame around every step: backdrop, title, the step's controls, an optional live preview, and the
/// Back / Continue bar with progress dots.
struct OnboardingView: View {
    let model: OnboardingModel
    static let previewWidth: CGFloat = 340

    var body: some View {
        let settings = model.settings.settings
        let theme = WispTheme.space(settings.spaces.first?.color ?? .breeze)
        ZStack {
            if !model.cameFromIntro {
                WindowBackdrop(theme: theme)
                    .ignoresSafeArea()
                OnboardingAtmosphere(theme: theme, intensity: model.step == .welcome ? 1 : 0.55)
                    .ignoresSafeArea()
            }
            if model.step == .welcome {
                WelcomeScreen(model: model, theme: theme)
                    .transition(.welcomeExit)
            } else {
                stepFrame(theme: theme)
                    .background {
                        if model.cameFromIntro {
                            // Keep the material behind the controls. A glass effect on the text itself
                            // can resolve to dark ink against the paused sky in Dark Mode.
                            RoundedRectangle(cornerRadius: 30, style: .continuous)
                                .fill(Color(nsColor: .windowBackgroundColor).opacity(0.86))
                                .wispSurface(cornerRadius: 30)
                                .wispShadow(radius: 26, y: 12, opacity: 0.16)
                        }
                    }
                    .transition(.setupCardEntrance)
            }
        }
        .frame(width: 880, height: 600)
        .buttonStyle(.wispSecondary)
        .wispControls()
        .environment(\.wispLightweight, settings.lightweightMode)
        .environment(\.wispMotion, settings.motion)
        .tint(theme.accent)
    }

    private func stepFrame(theme: WispTheme) -> some View {
        VStack(spacing: 0) {
            HStack(alignment: .top, spacing: 28) {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(model.step.title)
                            .wispTitleFont(26)
                        Text(model.step.subtitle)
                            .font(.system(size: 14))
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    ScrollView {
                        OnboardingStepContent(model: model, theme: theme)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.bottom, 8)
                    }
                    .scrollIndicators(.automatic)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if model.step.showsPreview {
                    // Sized so the column beside it keeps 400 pt: the card is 768 pt inside its padding, and a wider
                    // preview pushed the controls under it.
                    SetupPreview(settings: model.settings.settings)
                        .frame(width: Self.previewWidth, height: Self.previewWidth * 0.79)
                        .padding(.top, 70)
                }
            }
            .id(model.step)
            .transition(.setupStep(forward: model.forward))
            .padding(.horizontal, 40)
            .padding(.top, 48)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .modifier(StepSurface(overSky: model.cameFromIntro))
            .padding(16)
            footer(theme: theme)
                .padding(.horizontal, 32)
                .padding(.bottom, 20)
        }
    }

    private func footer(theme: WispTheme) -> some View {
        HStack {
            Button("Back", action: model.back)
                .opacity(model.canGoBack ? 1 : 0)
                .disabled(!model.canGoBack)
            Spacer()
            Button(model.isLastStep ? (model.isRerun ? "Done" : "Start browsing") : "Continue", action: model.next)
                .buttonStyle(.wispPrimary)
                .keyboardShortcut(.defaultAction)
                .controlSize(.large)
                .fixedSize()
        }
        // In the middle of the window, whatever the buttons on either side say ("Done" is narrower than "Continue").
        .overlay {
            HStack(spacing: 6) {
                ForEach(model.progressSteps) { step in
                    Capsule()
                        .fill(step == model.step ? AnyShapeStyle(theme.accent) : AnyShapeStyle(Color.primary.opacity(0.18)))
                        .frame(width: step == model.step ? 16 : 6, height: 6)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Step \(model.step.rawValue) of \(model.progressSteps.count)")
        }
    }
}

/// Over the sky the whole card already has a surface, including its footer.
private struct StepSurface: ViewModifier {
    let overSky: Bool

    func body(content: Content) -> some View {
        if overSky { content } else { content.wispSurface(cornerRadius: 18) }
    }
}

/// The mark settles into place before the welcome text and actions appear.
private struct WelcomeScreen: View {
    let model: OnboardingModel
    let theme: WispTheme
    @Environment(\.wispMotion) private var motion
    /// 0 nothing yet, 1 gust, 2 mark, 3 title, 4 tagline, 5 buttons.
    @State private var stage = 0
    @State private var gust: CGFloat = 0

    var body: some View {
        ZStack {
            if !model.cameFromIntro {
                GustSweep(progress: gust, tint: theme.accent)
                    .frame(height: 260)
                    .opacity(gust >= 1.35 ? 0 : 1)
            }
            VStack(spacing: 22) {
                Spacer()
                ZStack {
                    // The ripple the mark leaves as it lands.
                    Circle()
                        .stroke(theme.accent.opacity(0.5), lineWidth: 1.5)
                        .frame(width: 92, height: 92)
                        .scaleEffect(stage >= 2 ? 2.6 : 0.7)
                        .opacity(stage == 1 ? 0.8 : 0)
                    if stage >= 2 {
                        WispMark(size: 92, drawsIn: true)
                            .wispShadow(radius: 20, y: 8, opacity: 0.25)
                            .transition(.modifier(active: StepEffect(opacity: 0, blur: 18, scale: 0.4, offset: model.cameFromIntro ? 0 : -60),
                                                  identity: .identity))
                    }
                }
                .frame(width: 92, height: 92)
                .scaleEffect(model.cameFromIntro && stage < 3 ? 1.38 : 1)
                .offset(y: model.cameFromIntro && stage < 3 ? 126 : 0)
                VStack(spacing: 8) {
                    StaggeredText(text: OnboardingStep.welcome.title, font: .wispDisplay(36), shown: stage >= 3)
                        .foregroundStyle(WispPalette.ink)
                    Text(OnboardingStep.welcome.subtitle)
                        .font(.wispTagline(17))
                        .foregroundStyle(model.cameFromIntro ? AnyShapeStyle(WispPalette.ink.opacity(0.94)) : AnyShapeStyle(.secondary))
                        .opacity(stage >= 4 ? 1 : 0)
                        .blur(radius: stage >= 4 ? 0 : 6)
                        .offset(y: stage >= 4 ? 0 : 8)
                }
                VStack(spacing: 10) {
                    Button { model.finish(true) } label: {
                        Text("Start browsing").frame(width: 176)
                    }
                    .buttonStyle(WispPrimaryButtonStyle())
                    .keyboardShortcut(.defaultAction)
                    Button { model.go(to: .importing) } label: {
                        Text("Customize \(Brand.name)").frame(width: 220)
                    }
                    .controlSize(.extraLarge)
                }
                .padding(.top, 8)
                .disabled(stage < 5)
                .accessibilityHidden(stage < 5)
                .opacity(stage >= 5 ? 1 : 0)
                .offset(y: stage >= 5 ? 0 : 18)
                Text("Import, layout, look, privacy and more. About two minutes, and everything can be changed later.")
                    .font(.system(size: 12))
                    .frame(maxWidth: model.cameFromIntro ? 410 : nil)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(model.cameFromIntro ? AnyShapeStyle(WispPalette.ink.opacity(0.92)) : AnyShapeStyle(.secondary))
                    .opacity(stage >= 5 ? 1 : 0)
                Spacer()
            }
            .padding(40)
        }
        .task(id: model.waitsForIntro) {
            guard !model.waitsForIntro else { return }
            await playIntro()
        }
    }

    private func playIntro() async {
        guard stage == 0 else { return }
        if model.cameFromIntro {
            // Let the first wingbeat play against the sky before the title rises.
            guard motion.allowsAmbientMotion else { stage = 5; return }
            withMotion(motion) { stage = 2 }
            do { try await Task.sleep(for: .milliseconds(930)) } catch { return }
            withExpressiveMotion(motion) { stage = 3 }
            do { try await Task.sleep(for: .milliseconds(320)) } catch { return }
            withMotion(motion) { stage = 4 }
            do { try await Task.sleep(for: .milliseconds(180)) } catch { return }
            withMotion(motion) { stage = 5 }
            return
        }
        guard motion.allowsAmbientMotion else {
            // No big movement: show it all, letting the preset's (or Reduce Motion's) fade do the rest.
            withMotion(motion) { stage = 5 }
            gust = 2
            return
        }
        // A timed sweep, not a spring: it only runs when the guard above allows big movement.
        withMotion(motion, timeline: 1.1) { gust = 1.4 }
        let beats: [(stage: Int, wait: Double)] = [(1, 0.25), (2, 0.2), (3, 0.3), (4, 0.45), (5, 0.25)]
        for beat in beats {
            try? await Task.sleep(for: .seconds(beat.wait))
            guard !Task.isCancelled else { break }
            withExpressiveMotion(motion) { stage = beat.stage }
        }
        stage = 5
    }
}
