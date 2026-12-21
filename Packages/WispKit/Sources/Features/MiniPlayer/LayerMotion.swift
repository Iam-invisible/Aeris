import AppKit
import QuartzCore
import SwiftUI

// The mini player's two moving parts (the aura's drifting colors and the record's turning label) are drawn once
// into pictures and then moved by Core Animation, which runs in the system's render server.
//
// Why: a `TimelineView` ticking 24–30 times a second inside the window's SwiftUI tree made AppKit lay out the
// whole window on every tick. With a song playing that kept Wisp's main thread about 40% busy, which delayed each
// click on a link by ~10 ms before WebKit could start loading (DECISIONS.md "Faster page loads: no ticking
// mini player"). Moved by Core Animation, they cost the main thread nothing between changes.

/// The aura's backdrop: three still frames of the cover's color mesh, cross-fading on slow, out-of-step cycles so
/// the colors keep drifting without visibly looping. Holds the first frame while still.
struct DriftingMesh: NSViewRepresentable {
    /// The mesh's points at three moments; one picture is drawn for each.
    let frames: [[SIMD2<Float>]]
    let colors: [Color]
    let isMoving: Bool

    func makeNSView(context: Context) -> DriftingMeshView { DriftingMeshView() }

    func updateNSView(_ view: DriftingMeshView, context: Context) {
        view.update(frames: frames, colors: colors, isMoving: isMoving)
    }
}

/// The view behind `DriftingMesh`.
final class DriftingMeshView: NSView {
    private let layersInOrder = [CALayer(), CALayer(), CALayer()]
    /// How long each upper frame takes to fade in and out again; out of step so the mix never repeats soon.
    private static let cycles: [CFTimeInterval] = [0, 9, 14]
    private var frames: [[SIMD2<Float>]] = []
    private var colors: [Color] = []
    private var isMoving = false
    private var drawnSize = CGSize.zero
    private var drawnColors: [Color] = []

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        for layer in layersInOrder {
            layer.contentsGravity = .resize
            layer.actions = ["contents": NSNull(), "bounds": NSNull(), "position": NSNull(), "opacity": NSNull()]
            self.layer?.addSublayer(layer)
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    func update(frames: [[SIMD2<Float>]], colors: [Color], isMoving: Bool) {
        let changed = colors != self.colors
        self.frames = frames
        self.colors = colors
        if changed { needsLayout = true }
        if isMoving != self.isMoving {
            self.isMoving = isMoving
            applyMotion()
        }
    }

    override func layout() {
        super.layout()
        for layer in layersInOrder { layer.frame = bounds }
        guard bounds.width > 1, bounds.height > 1,
              bounds.size != drawnSize || colors != drawnColors else { return }
        drawnSize = bounds.size
        drawnColors = colors
        for (layer, points) in zip(layersInOrder, frames) {
            // The mesh is soft, so drawing it at 1× and letting Core Animation scale it up looks the same.
            let renderer = ImageRenderer(content: MeshGradient(width: 3, height: 3, points: points, colors: colors,
                                                               smoothsColors: true)
                .frame(width: bounds.width, height: bounds.height))
            renderer.scale = 1
            layer.contents = renderer.cgImage
        }
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        applyMotion()
    }

    private func applyMotion() {
        for (index, layer) in layersInOrder.enumerated() where index > 0 {
            layer.removeAnimation(forKey: "drift")
            layer.opacity = 0
            guard isMoving, window != nil else { continue }
            let fade = CABasicAnimation(keyPath: "opacity")
            fade.fromValue = 0
            fade.toValue = 1
            fade.duration = Self.cycles[index]
            fade.autoreverses = true
            fade.repeatCount = .infinity
            fade.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            fade.isRemovedOnCompletion = false
            layer.add(fade, forKey: "drift")
        }
    }
}

/// A picture that turns like a record's label: drawn once, turned by Core Animation, and held at its angle while
/// paused so it picks up where it left off.
struct SpinningPicture<Content: View>: NSViewRepresentable {
    /// Redraws the picture only when this changes (the cover, say).
    let id: AnyHashable
    let secondsPerTurn: CFTimeInterval
    let isSpinning: Bool
    @ViewBuilder let content: () -> Content

    func makeNSView(context: Context) -> SpinningPictureView { SpinningPictureView() }

    func updateNSView(_ view: SpinningPictureView, context: Context) {
        if view.drawnID != id {
            view.drawnID = id
            let renderer = ImageRenderer(content: content().environment(\.colorScheme, .dark))
            renderer.scale = view.window?.backingScaleFactor ?? 2
            view.picture.contents = renderer.cgImage
        }
        view.secondsPerTurn = secondsPerTurn
        view.setSpinning(isSpinning)
    }
}

/// The view behind `SpinningPicture`.
final class SpinningPictureView: NSView {
    let picture = CALayer()
    var drawnID: AnyHashable?
    var secondsPerTurn: CFTimeInterval = 1.8
    private var isSpinning = false
    /// Where the picture rests while not turning, in radians.
    private var angle: CGFloat = 0

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        picture.contentsGravity = .resizeAspect
        picture.actions = ["contents": NSNull(), "bounds": NSNull(), "position": NSNull(), "transform": NSNull()]
        layer?.addSublayer(picture)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func layout() {
        super.layout()
        picture.bounds = bounds
        picture.position = CGPoint(x: bounds.midX, y: bounds.midY)
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        applySpin()
    }

    func setSpinning(_ spinning: Bool) {
        guard spinning != isSpinning else { return }
        isSpinning = spinning
        applySpin()
    }

    private func applySpin() {
        // Keep wherever the turning had got to, so pausing doesn't snap the label back.
        if let current = picture.presentation()?.value(forKeyPath: "transform.rotation.z") as? CGFloat {
            angle = current
        }
        picture.removeAnimation(forKey: "spin")
        picture.setAffineTransform(CGAffineTransform(rotationAngle: angle))
        guard isSpinning, window != nil else { return }
        let spin = CABasicAnimation(keyPath: "transform.rotation.z")
        spin.fromValue = angle
        spin.toValue = angle - 2 * .pi // clockwise: this layer's y axis points up
        spin.duration = secondsPerTurn
        spin.repeatCount = .infinity
        spin.isRemovedOnCompletion = false
        picture.add(spin, forKey: "spin")
    }
}
