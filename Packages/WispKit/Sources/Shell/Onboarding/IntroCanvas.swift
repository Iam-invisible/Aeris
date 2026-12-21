import AppKit
import CoreImage.CIFilterBuiltins
import DesignSystem
import SwiftUI

/// One transparent window. Only the scenery goes through the soft edge, so even on a
/// small display every control stays sharp and keeps its normal hit target.
@MainActor
final class IntroCanvas: NSView {
    static func frame(in visible: CGRect) -> CGRect {
        let width = (min(visible.width, visible.height * 16 / 9) * 0.97).rounded(.down)
        let height = min(visible.height * 0.97, width * 0.68).rounded(.down)
        return CGRect(x: (visible.midX - width / 2).rounded(), y: (visible.midY - height / 2).rounded(),
                      width: width, height: height)
    }

    init(size: CGSize, sequence: IntroOverlayController) {
        super.init(frame: CGRect(origin: .zero, size: size))
        wantsLayer = true
        let scene = NSView(frame: bounds)
        scene.wantsLayer = true
        addSubview(scene)
        let stage = NSHostingView(rootView: IntroStage(sequence: sequence))
        stage.frame = bounds
        scene.addSubview(stage)

        // Composite the live AVPlayerLayer and Metal drawable together. A single
        // mask avoids a bright seam while the two views overlap at the horizon.
        let masks = IntroMist(size: size)
        scene.layer?.mask = mask(masks.opacity)
        // Lose fine detail first, then diffuse color over the outer fade. Both
        // filters sit below the controls and leave the center untouched.
        addBlur(to: scene, radius: min(7, size.height * 0.006), image: masks.soft)
        addBlur(to: scene, radius: min(40, size.height * 0.034), image: masks.blur)

        let controls = NSHostingView(rootView: IntroControls(sequence: sequence))
        controls.frame = bounds
        addSubview(controls)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Use init(size:sequence:)") }

    private func addBlur(to scene: NSView, radius: CGFloat, image: CGImage?) {
        let haze = NSView(frame: bounds)
        haze.wantsLayer = true
        let blur = CIFilter.gaussianBlur()
        blur.radius = Float(radius)
        haze.layer?.backgroundFilters = [blur]
        haze.layer?.mask = mask(image)
        scene.addSubview(haze)
    }

    private func mask(_ image: CGImage?) -> CALayer {
        let layer = CALayer()
        layer.frame = bounds
        layer.contents = image
        return layer
    }
}

private struct IntroControls: View {
    let sequence: IntroOverlayController

    var body: some View {
        GeometryReader { frame in
            if sequence.phase == .setup {
                OnboardingView(model: sequence.model)
                    .scaleEffect(min(1, frame.size.width / 928, frame.size.height / 648))
                    .frame(width: frame.size.width, height: frame.size.height)
                    .transition(.modifier(active: StepEffect(opacity: 0, blur: 12, scale: 1.04, offset: 0),
                                          identity: .identity))
            }
        }
    }
}

/// All three gradients use distance from the same rounded perimeter. Measure
/// in units of window height so the fade has the same thickness on every side.
struct IntroMist {
    let opacity: CGImage?
    let soft: CGImage?
    let blur: CGImage?

    init(size: CGSize) {
        let width = 384, height = 240
        let aspect = Double(size.width / max(1, size.height))
        let corner = 0.31
        var alpha = [UInt8](repeating: 0, count: 4 * width * height)
        var fine = alpha
        var diffuse = alpha
        for row in 0..<height {
            let y = Double(min(row, height - 1 - row)) / Double(height - 1)
            for col in 0..<width {
                let x = Double(min(col, width - 1 - col)) * aspect / Double(width - 1)
                let inset = corner - hypot(max(0, corner - x), max(0, corner - y))
                let i = (row * width + col) * 4 + 3
                alpha[i] = Self.smooth(inset / 0.174)
                fine[i] = Self.smooth((0.20 - inset) / 0.085)
                diffuse[i] = Self.smooth((0.145 - inset) / 0.103)
            }
        }
        func image(_ bytes: [UInt8]) -> CGImage? {
            guard let data = CGDataProvider(data: Data(bytes) as CFData) else { return nil }
            return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32,
                           bytesPerRow: 4 * width, space: CGColorSpaceCreateDeviceRGB(),
                           bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                           provider: data, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
        }
        opacity = image(alpha)
        soft = image(fine)
        blur = image(diffuse)
    }

    private static func smooth(_ value: Double) -> UInt8 {
        let t = max(0, min(1, value))
        return UInt8((255 * t * t * (3 - 2 * t)).rounded())
    }
}
