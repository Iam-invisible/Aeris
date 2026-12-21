import AppKit
import AVFoundation
import BrowserCore
import DesignSystem

/// One window from the valley film through the interactive flight into the browser.
@MainActor @Observable
final class IntroOverlayController {
    enum Phase { case opening, setup, departing, revealing }
    private(set) var phase = Phase.opening
    private(set) var visible = false
    private(set) var hasSky = false
    let window: NSWindow
    let player: AVPlayer
    let model: OnboardingModel
    private(set) var backdrop: FlightBackdrop?
    // The live camera starts at the film’s last pose.
    static let sky = CMTime(value: 15, timescale: 1)
    @ObservationIgnored private var preparedSky: FlightBackdrop?
    @ObservationIgnored private var playback: Task<Void, Never>?
    @ObservationIgnored private var reveal: ((CloudReveal?) -> Void)?

    init(screen: NSScreen, model: OnboardingModel) {
        self.model = model
        player = AVPlayer()
        player.actionAtItemEnd = .pause
        let frame = IntroCanvas.frame(in: screen.visibleFrame)
        let window = IntroWindow(contentRect: frame, styleMask: [.borderless, .closable],
                                 backing: .buffered, defer: false)
        self.window = window
        window.setFrame(frame, display: false)
        window.backgroundColor = .clear
        window.isOpaque = false
        window.hasShadow = false
        window.isReleasedWhenClosed = false
        window.animationBehavior = .none
        window.title = "Welcome to \(Brand.name)"
        window.onInput = { [weak self] in self?.skip() ?? false }
        window.contentView = IntroCanvas(size: frame.size, sequence: self)
    }

    func play() {
        guard phase == .opening, playback == nil else { return }
        playback = Task { [weak self] in
            let url = await FirstRunFilm.shared.prepare()
            guard let self, !Task.isCancelled, phase == .opening else { return }
            guard let url else { startAtSky(); return }
            let item = AVPlayerItem(url: url)
            item.forwardPlaybackEndTime = Self.sky
            player.replaceCurrentItem(with: item)
            player.play()
            let reachedSky = await waitForMovie(until: Self.sky.seconds)
            guard !Task.isCancelled else { return }
            if reachedSky { welcome(withSky: true) } else { startAtSky() }
        }
    }

    /// The film may have already been removed. The moving sky, wind and cloud exit
    /// are independent of the recording and can still carry the whole walkthrough.
    private func startAtSky() {
        if model.settings.settings.motion.allowsAmbientMotion, preparedSky == nil {
            preparedSky = FlightBackdrop(muted: player.isMuted)
        }
        welcome(withSky: preparedSky != nil)
    }

    @discardableResult func skip() -> Bool {
        switch phase {
        case .opening:
            playback?.cancel()
            player.pause()
            startAtSky()
        case .setup: return false
        case .departing: uncoverBrowser(animated: false)
        case .revealing: playback?.cancel()
        }
        return true
    }

    private func waitForMovie(until end: Double) async -> Bool {
        var prepared = false
        var last = -1.0
        var advanced = ContinuousClock.now
        while !Task.isCancelled, let item = player.currentItem, item.status != .failed {
            let time = item.currentTime().seconds
            if item.status == .readyToPlay, time >= end - 0.025 { return true }
            // Prepare while the valley is still playing. Bring up the loop under the
            // last half second of film audio so the logo never lands in silence.
            if time >= end - 3, !prepared {
                prepared = true
                preparedSky = FlightBackdrop(muted: player.isMuted)
            }
            if time >= end - 0.6 { preparedSky?.startWind(lead: end - time) }
            if time > last {
                last = time
                advanced = .now
            }
            // On a busy Mac the first 4K decode can take longer than a mid-flight stall.
            let timeout: Duration = time > 0 ? .seconds(2) : .seconds(6)
            if advanced.duration(to: .now) > timeout || !model.settings.settings.motion.allowsAmbientMotion {
                return false
            }
            try? await Task.sleep(for: .milliseconds(25))
        }
        return false
    }

    func firstFrame() {
        guard !visible, phase != .revealing else { return }
        withMotion(model.settings.settings.motion) { visible = true }
    }

    private func welcome(withSky: Bool) {
        player.pause()
        let sky = withSky ? preparedSky : nil
        preparedSky = nil
        hasSky = withSky
        model.cameFromIntro = withSky
        model.waitsForIntro = false
        // Keep the last frame under the live sky until it draws. It is also the
        // fallback on machines without Metal.
        sky?.onFirstFrame = { [weak self] in self?.releaseFilm() }
        firstFrame()
        withMotion(model.settings.settings.motion) {
            backdrop = sky
            phase = .setup
        }
    }

    private func releaseFilm() {
        guard phase == .setup else { return }
        playback = Task { [weak self] in
            do { try await Task.sleep(for: .milliseconds(480)) } catch { return }
            guard let self, phase == .setup else { return }
            player.replaceCurrentItem(with: nil)
        }
    }

    /// Remove the controls before accelerating. Opening the real browser underneath the
    /// opaque cloud lets the first layout and key-window change happen out of sight.
    func depart(reveal: @escaping (CloudReveal?) -> Void) {
        guard self.reveal == nil, phase != .revealing else { return }
        self.reveal = reveal
        playback?.cancel()
        let motion = model.settings.settings.motion
        guard hasSky, let backdrop, motion.allowsAmbientMotion else {
            uncoverBrowser(animated: false)
            return
        }
        window.hidesOnDeactivate = true
        window.level = .floating
        withMotion(motion) { phase = .departing }
        playback = Task { [weak self] in
            guard let self else { return }
            do { try await Task.sleep(for: .milliseconds(440)) } catch { return }
            guard backdrop.drewSky else { uncoverBrowser(animated: false); return }
            player.replaceCurrentItem(with: nil)
            backdrop.depart()
            do { try await Task.sleep(for: .seconds(FlightCamera.arrival)) } catch { return }
            guard !Task.isCancelled else { return }
            uncoverBrowser()
        }
    }

    private func uncoverBrowser(animated: Bool = true) {
        guard let reveal else { return }
        self.reveal = nil
        playback?.cancel()
        player.pause()
        backdrop?.quiet()
        let motion = model.settings.settings.motion
        withMotion(motion) { phase = .revealing }
        // The app drops its setup controller as it opens the browser. Retain it
        // through the last drawable, even when the user skips the reveal.
        let owner = window.windowController
        guard animated, motion.allowsAmbientMotion, let backdrop else {
            reveal(nil)
            dismiss()
            return
        }
        let cloud = CloudReveal()
        reveal(cloud)
        playback = Task {
            await cloud.clear(over: window, sky: backdrop, motion: motion)
            withExtendedLifetime(owner) { dismiss() }
        }
    }

    private func dismiss() {
        playback = nil
        player.replaceCurrentItem(with: nil)
        backdrop?.stop()
        window.orderOut(nil)
        window.contentView = nil
        backdrop = nil
    }
}

private final class IntroWindow: NSWindow {
    var onInput: (() -> Bool)?
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }

    override func sendEvent(_ event: NSEvent) {
        switch event.type {
        case .keyDown, .leftMouseDown, .rightMouseDown, .otherMouseDown:
            if onInput?() == true { return }
        default: break
        }
        super.sendEvent(event)
    }
}
