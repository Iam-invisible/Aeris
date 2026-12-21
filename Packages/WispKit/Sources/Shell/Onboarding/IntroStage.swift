import AppKit
import AVFoundation
import DesignSystem
import SwiftUI

/// The film, live sky and contrast tint share one soft perimeter throughout the flight.
struct IntroStage: View {
    let sequence: IntroOverlayController
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var active = true
    @State private var layer = AVPlayerLayer()
    @State private var amount: CGFloat = 0

    var body: some View {
        let model = sequence.model
        GeometryReader { frame in
            ZStack {
                FilmSurface(layer: layer, amount: amount)
                    .task(id: sequence.visible) { await fadeFilm() }
                    .accessibilityHidden(true)
                if let sky = sequence.backdrop {
                    let moving = !reduceMotion && model.settings.settings.motion.allowsAmbientMotion
                    FlightSurface(sky: sky, moving: moving && active, amount: amount)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                        .transition(.opacity)
                        .task {
                            for _ in 0..<15 where !sky.drewSky {
                                sky.prime()
                                do { try await Task.sleep(for: .milliseconds(60)) } catch { return }
                            }
                        }
                        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didResignActiveNotification)) { _ in
                            active = false
                        }
                        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                            active = true
                        }
                }
                if sequence.phase == .setup {
                    if sequence.hasSky {
                        let shade = scheme == .dark ? Color(red: 0.025, green: 0.08, blue: 0.16) : Color.white
                        let welcome = model.step == .welcome
                        RadialGradient(colors: [shade.opacity(welcome ? 0.55 : 0.16), shade.opacity(0.03)],
                                       center: .center, startRadius: frame.size.height * 0.16,
                                       endRadius: max(frame.size.width, frame.size.height) * 0.56)
                            .allowsHitTesting(false)
                    } else {
                        Color(nsColor: .windowBackgroundColor)
                    }
                }
            }
            .frame(width: frame.size.width, height: frame.size.height)
        }
        .ignoresSafeArea()
        .task {
            layer.player = sequence.player
            sequence.play()
            while !layer.isReadyForDisplay, sequence.phase == .opening {
                do { try await Task.sleep(for: .milliseconds(16)) } catch { return }
            }
            if layer.isReadyForDisplay { sequence.firstFrame() }
        }
    }

    // A player layer is composited outside SwiftUI. Sample the fade explicitly because
    // NSViewRepresentable can receive only the final value of a SwiftUI animation.
    private func fadeFilm() async {
        let motion = sequence.model.settings.settings.motion
        let from = amount
        let to: CGFloat = sequence.visible ? 1 : 0
        guard from != to, motion.allowsAmbientMotion else { amount = to; return }
        let duration: Double = switch motion {
        case .calm: 0.90
        case .standard: 0.72
        case .snappy: 0.48
        case .off: 0
        }
        let start = ContinuousClock.now
        while !Task.isCancelled {
            let elapsed = start.duration(to: .now)
            let t = min(1, elapsed / Duration.seconds(duration))
            amount = from + (to - from) * t * t * (3 - 2 * t)
            if t == 1 { return }
            do { try await Task.sleep(for: .milliseconds(16)) } catch { return }
        }
    }
}

private struct FilmSurface: NSViewRepresentable {
    let layer: AVPlayerLayer
    let amount: CGFloat

    func makeNSView(context: Context) -> NSView {
        let view = FilmView()
        view.wantsLayer = true
        layer.videoGravity = .resizeAspectFill
        layer.contentsScale = NSScreen.main?.backingScaleFactor ?? 2
        layer.frame = view.bounds
        view.layer?.addSublayer(layer)
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {
        let p = min(1, max(0, amount))
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.opacity = Float(p)
        CATransaction.commit()
    }
}

private final class FilmView: NSView {
    override func layout() {
        super.layout()
        guard let film = layer?.sublayers?.first as? AVPlayerLayer else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        film.contentsScale = window?.backingScaleFactor ?? film.contentsScale
        film.frame = bounds
        CATransaction.commit()
    }
}
