import AVFAudio
import MetalKit
import SwiftUI

/// The live view behind setup. Drawing and the wingbeat loop share a clock, independent
/// of which setup step is on screen. The controls never move with the camera.
@MainActor
final class FlightBackdrop: MTKView {
    private let sky: FlightSky
    private let wind: AVAudioPlayer?
    private let rush: AVAudioPlayer?
    private var began: CFTimeInterval?
    private var elapsed = 0.0
    private var launch: CFTimeInterval?
    var clearing: Float = 0
    private(set) var drewSky = false
    var onFirstFrame: (() -> Void)?

    init?(muted: Bool) {
        guard let device = MTLCreateSystemDefaultDevice(),
              let resources = Bundle.module.url(forResource: "Flight", withExtension: nil),
              let renderer = try? FlightSky(device: device, resources: resources) else { return nil }
        sky = renderer
        wind = muted ? nil : try? AVAudioPlayer(contentsOf: resources.appending(path: "Hover.m4a"))
        rush = muted ? nil : try? AVAudioPlayer(contentsOf: resources.appending(path: "Dive.m4a"))
        super.init(frame: .zero, device: device)
        isPaused = true
        layer?.isOpaque = false
        preferredFramesPerSecond = 30
        wind?.numberOfLoops = -1
        wind?.prepareToPlay()
        rush?.prepareToPlay()
    }

    @available(*, unavailable)
    required init(coder: NSCoder) { fatalError("Use init(muted:)") }

    func startWind(lead: Double = 0) {
        guard let wind, !wind.isPlaying else { return }
        if lead > 0 { wind.currentTime = max(0, wind.duration - lead) }
        wind.volume = 0
        wind.play()
        wind.setVolume(1, fadeDuration: 0.42)
    }

    func hover(moving: Bool) {
        guard launch == nil else { return }
        if moving, began == nil {
            began = CACurrentMediaTime()
            startWind()
            isPaused = false
        } else if !moving {
            if let began { elapsed += CACurrentMediaTime() - began }
            self.began = nil
            isPaused = true
            wind?.pause()
        }
    }

    func depart() {
        guard launch == nil else { return }
        launch = CACurrentMediaTime()
        preferredFramesPerSecond = 60
        isPaused = false
        wind?.setVolume(0, fadeDuration: 1.35)
        rush?.play()
    }

    func quiet() {
        wind?.setVolume(0, fadeDuration: 0.25)
        rush?.setVolume(0, fadeDuration: 0.65)
    }

    func stop() {
        isPaused = true
        wind?.stop()
        rush?.stop()
        releaseDrawables()
    }

    /// A hidden or covered window may have its display link suspended. Prime its first
    /// drawable as soon as SwiftUI has attached the view and given it a size.
    func prime() {
        guard !drewSky, !bounds.isEmpty, window != nil else { return }
        drawableSize = convertToBacking(bounds).size
        draw()
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let pass = currentRenderPassDescriptor, let drawable = currentDrawable,
              let commands = sky.queue.makeCommandBuffer(),
              let encoder = commands.makeRenderCommandEncoder(descriptor: pass) else { return }
        let now = CACurrentMediaTime()
        let t = elapsed + (began.map { now - $0 } ?? 0)
        let camera = FlightCamera(size: drawableSize, hover: t, departure: launch.map { now - $0 } ?? 0,
                                  clearing: clearing)
        sky.encode(camera, into: encoder)
        commands.present(drawable)
        commands.commit()
        if !drewSky {
            drewSky = true
            onFirstFrame?()
            onFirstFrame = nil
        }
    }
}

struct FlightSurface: NSViewRepresentable {
    let sky: FlightBackdrop
    let moving: Bool
    let amount: CGFloat

    func makeNSView(context: Context) -> FlightBackdrop { sky }

    func updateNSView(_ view: FlightBackdrop, context: Context) {
        view.alphaValue = amount
        view.hover(moving: moving)
    }

    static func dismantleNSView(_ view: FlightBackdrop, coordinator: ()) {
        view.stop()
    }
}
