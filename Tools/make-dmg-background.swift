// Draws the background of Aeris's DMG window: the window you drag Aeris into Applications from.
//
// A night sky like the app icon (near-black, lifted a touch in the middle) with Aeris's faint wind lines, and one
// smoky gust that blows from Aeris toward Applications and ends in the brand curl, with a thinner trail under it
// (like `WispGlyph`). The gust is rendered like the icon's (Tools/make-icon.swift): many faint fibers, blurred,
// with a white glow, so it reads as air. Wordmark and hint on top, the version at the bottom.
//
// Finder draws the item names under the icons itself, black in Light Mode and white in Dark Mode, whatever the
// background. So each name sits on a mid-gray plate (#777, about 4.5:1 against both black and white).
//
// The layout must match the Finder positions in scripts/release.sh (`DMGLayout` below is the one place for it).
// Usage (compiled, the interpreter is slow at this many strokes):
//   swiftc -O Tools/make-dmg-background.swift -o /tmp/make-dmg-background
//   /tmp/make-dmg-background <output folder> <version>   → background.png (660×400) and background@2x.png
import AppKit
import CoreImage
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// The window in points (Finder content area), and where Finder puts the two icons (their centers).
enum DMGLayout {
    static let width = 660.0, height = 400.0
    static let iconSize = 112.0
    static let wisp = (x: 170.0, y: 196.0)
    static let applications = (x: 490.0, y: 196.0)
    /// The middle of Finder's name label, below each icon (measured in the mounted window).
    static let labelY = wisp.y + iconSize / 2 + 15
}

let arguments = CommandLine.arguments
let outputFolder = URL(fileURLWithPath: arguments.count > 1 ? arguments[1] : ".")
let version = arguments.count > 2 ? arguments[2] : ""
try? FileManager.default.createDirectory(at: outputFolder, withIntermediateDirectories: true)

typealias Point = (x: Double, y: Double)

// MARK: Helpers (as in make-icon.swift)

struct Random {
    var state: UInt64
    mutating func next() -> Double {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return Double(state >> 11) / Double(1 << 53)
    }
    mutating func gaussian() -> Double {
        let u = max(next(), 1e-9), v = next()
        return sqrt(-2 * log(u)) * cos(2 * .pi * v)
    }
}

func bezier(_ s: [Point], _ t: Double) -> Point {
    let u = 1 - t
    let a = u * u * u, b = 3 * u * u * t, c = 3 * u * t * t, d = t * t * t
    return (a * s[0].x + b * s[1].x + c * s[2].x + d * s[3].x, a * s[0].y + b * s[1].y + c * s[2].y + d * s[3].y)
}

func smoothstep(_ e0: Double, _ e1: Double, _ x: Double) -> Double {
    let t = min(max((x - e0) / (e1 - e0), 0), 1)
    return t * t * (3 - 2 * t)
}

/// `count + 1` points evenly spaced along the path, with the normal at each.
func resample(_ segments: [[Point]], count: Int) -> (points: [Point], normals: [Point]) {
    var raw: [Point] = []
    for s in segments { for i in 0..<400 { raw.append(bezier(s, Double(i) / 400)) } }
    raw.append(segments.last![3])
    var lengths = [0.0]
    for i in 1..<raw.count { lengths.append(lengths[i - 1] + hypot(raw[i].x - raw[i - 1].x, raw[i].y - raw[i - 1].y)) }
    var points: [Point] = []
    var j = 0
    for k in 0...count {
        let target = lengths.last! * Double(k) / Double(count)
        while j < lengths.count - 2 && lengths[j + 1] < target { j += 1 }
        let f = (target - lengths[j]) / max(lengths[j + 1] - lengths[j], 1e-9)
        points.append((raw[j].x + (raw[j + 1].x - raw[j].x) * f, raw[j].y + (raw[j + 1].y - raw[j].y) * f))
    }
    let normals: [Point] = (0...count).map { k in
        let a = points[max(k - 1, 0)], b = points[min(k + 1, count)]
        let dx = b.x - a.x, dy = b.y - a.y, l = max(hypot(dx, dy), 1e-9)
        return (-dy / l, dx / l)
    }
    return (points, normals)
}

// MARK: The gust (points, y down)

/// From just past Aeris's icon, a long low sweep that rises into the brand curl before Applications.
let gust: [[Point]] = [
    [(232, 206), (280, 222), (330, 226), (370, 211)],
    [(370, 211), (398, 200), (409, 174), (395, 159)],
    [(395, 159), (382, 146), (362, 151), (363, 167)],
    [(363, 167), (364, 176), (373, 180), (381, 175)],
]
/// The thinner trail under it, fading out before the folder.
let trail: [[Point]] = [
    [(248, 238), (296, 250), (344, 251), (396, 238)],
]

let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!

func render(scale: Double) -> CGImage {
    let width = Int(DMGLayout.width * scale), height = Int(DMGLayout.height * scale)
    var random = Random(state: 0x444D_4721)

    // Fibers, on their own transparent layer so they can be blurred and glowed.
    let smokeContext = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                 space: sRGB, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    smokeContext.translateBy(x: 0, y: CGFloat(height))
    smokeContext.scaleBy(x: 1, y: -1)
    smokeContext.setBlendMode(.plusLighter)
    smokeContext.setLineCap(.round)

    func drawWisp(_ segments: [[Point]], filaments: Int, strength: Double, maxHalf: Double, twistTurns: Double,
                  twistPhase: Double, tailFade: Double) {
        let steps = 600
        let (points, normals) = resample(segments, count: steps)
        for _ in 0..<filaments {
            let across = max(-1.2, min(1.2, random.gaussian() * 0.5))
            let depth = random.next() * 2 - 1
            let jitter = random.gaussian() * 0.12
            let f0 = 0.6 + random.next() * 1.4, p0 = random.next() * 6.28
            let f1 = 2 + random.next() * 4, p1 = random.next() * 6.28
            let f2 = 10 + random.next() * 16, p2 = random.next() * 6.28
            let start = random.next() * 0.04, end = 0.95 + random.next() * 0.05
            let lineWidth = (0.4 + random.next() * 1.2) * scale
            let brightness = 0.3 + random.next() * 0.7
            var previous: CGPoint?
            for k in 0...steps {
                let t = Double(k) / Double(steps)
                guard t >= start, t <= end else { previous = nil; continue }
                let half = maxHalf * (0.55 + 0.45 * smoothstep(0, 0.45, t)) * (1 - 0.65 * smoothstep(0.7, 1, t))
                let angle = twistPhase + twistTurns * 6.28 * pow(t, 0.9)
                let drift = across + 0.22 * sin(f0 * t * 6.28 + p0)
                let projected = drift * cos(angle) + 0.18 * depth * sin(angle)
                let fray = (0.05 + 0.22 * pow(t, 2)) * (sin(f1 * t * 6.28 + p1) * 0.6 + sin(f2 * t * 6.28 + p2) * 0.4 + jitter)
                let offset = half * (projected + fray)
                let p = points[k], n = normals[k]
                let current = CGPoint(x: (p.x + n.x * offset) * scale, y: (p.y + n.y * offset) * scale)
                if let previous {
                    let fade = pow(smoothstep(start, start + 0.35, t), 1.6) * (1 - smoothstep(end - tailFade, end, t))
                    let alpha = 0.0075 * strength * brightness * fade
                    smokeContext.setStrokeColor(CGColor(srgbRed: 0.96, green: 0.98, blue: 1.0, alpha: alpha))
                    smokeContext.setLineWidth(lineWidth)
                    smokeContext.move(to: previous)
                    smokeContext.addLine(to: current)
                    smokeContext.strokePath()
                }
                previous = current
            }
        }
    }
    drawWisp(gust, filaments: 900, strength: 1, maxHalf: 17, twistTurns: 0.9, twistPhase: 0.2, tailFade: 0.07)
    drawWisp(trail, filaments: 400, strength: 0.6, maxHalf: 7, twistTurns: 0.6, twistPhase: 0.5, tailFade: 0.45)

    let fibers = CIImage(cgImage: smokeContext.makeImage()!)
    func blurred(_ sigma: Double) -> CIImage {
        fibers.clampedToExtent().applyingGaussianBlur(sigma: sigma * scale).cropped(to: fibers.extent)
    }
    func tinted(_ image: CIImage, _ a: Double) -> CIImage {
        image.applyingFilter("CIColorMatrix", parameters: [
            "inputRVector": CIVector(x: a, y: 0, z: 0, w: 0), "inputGVector": CIVector(x: 0, y: a, z: 0, w: 0),
            "inputBVector": CIVector(x: 0, y: 0, z: a, w: 0), "inputAVector": CIVector(x: 0, y: 0, z: 0, w: a),
        ])
    }
    func adding(_ a: CIImage, _ b: CIImage) -> CIImage {
        a.applyingFilter("CIAdditionCompositing", parameters: [kCIInputBackgroundImageKey: b])
    }
    let smoke = adding(adding(tinted(blurred(24), 0.9), tinted(blurred(7), 0.45)),
                       adding(tinted(blurred(0.4), 0.75), tinted(blurred(1.6), 0.4)))
    let smokeImage = CIContext(options: [.workingColorSpace: sRGB])
        .createCGImage(smoke, from: fibers.extent, format: .RGBA8, colorSpace: sRGB)!

    // The picture itself.
    let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: sRGB,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    let full = CGRect(x: 0, y: 0, width: width, height: height)

    // Night, lifted a little behind the gust like the icon's top edge.
    context.setFillColor(CGColor(srgbRed: 0.043, green: 0.043, blue: 0.047, alpha: 1))
    context.fill(full)
    let lift = CGGradient(colorsSpace: sRGB, colors: [
        CGColor(srgbRed: 0.16, green: 0.165, blue: 0.18, alpha: 1),
        CGColor(srgbRed: 0.043, green: 0.043, blue: 0.047, alpha: 0),
    ] as CFArray, locations: [0, 1])!
    let liftCenter = CGPoint(x: 330 * scale, y: (DMGLayout.height - 190) * scale)
    context.drawRadialGradient(lift, startCenter: liftCenter, startRadius: 0, endCenter: liftCenter,
                               endRadius: 360 * scale, options: [])

    // Draw the rest y-down, in points.
    context.translateBy(x: 0, y: CGFloat(height))
    context.scaleBy(x: scale, y: -scale)

    // Aeris's wind lines (`WispStreamlinesShape`), very faint.
    let lines = CGMutablePath()
    let rect = CGRect(x: 0, y: 0, width: DMGLayout.width, height: DMGLayout.height)
    let count = 13
    for index in 0..<count {
        let t = CGFloat(index) / CGFloat(count - 1)
        let y = rect.minY + rect.height * (0.12 + t * 0.80)
        let lift = rect.height * 0.16 * (1 - t)
        let dip = rect.height * 0.14 * t
        lines.move(to: CGPoint(x: rect.minX - 20, y: y + rect.height * 0.07))
        lines.addCurve(to: CGPoint(x: rect.maxX + 20, y: y - rect.height * 0.09 + t * rect.height * 0.04),
                       control1: CGPoint(x: rect.minX + rect.width * 0.35, y: y - lift),
                       control2: CGPoint(x: rect.minX + rect.width * 0.62, y: y + dip))
    }
    context.addPath(lines)
    context.setStrokeColor(CGColor(gray: 1, alpha: 0.045))
    context.setLineWidth(1)
    context.strokePath()

    // A soft pool of light under each icon, so they sit on something.
    for center in [DMGLayout.wisp, DMGLayout.applications] {
        let pool = CGGradient(colorsSpace: sRGB, colors: [CGColor(gray: 1, alpha: 0.07), CGColor(gray: 1, alpha: 0)] as CFArray,
                              locations: [0, 1])!
        context.saveGState()
        context.translateBy(x: center.x, y: center.y + DMGLayout.iconSize * 0.42)
        context.scaleBy(x: 1, y: 0.22)
        context.drawRadialGradient(pool, startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: 78, options: [])
        context.restoreGState()
    }

    // The gust.
    context.saveGState()
    context.translateBy(x: 0, y: DMGLayout.height)
    context.scaleBy(x: 1, y: -1)
    context.setBlendMode(.screen)
    context.draw(smokeImage, in: CGRect(x: 0, y: 0, width: DMGLayout.width, height: DMGLayout.height))
    context.restoreGState()

    // Name plates for Finder's labels.
    for (center, width) in [(DMGLayout.wisp, 74.0), (DMGLayout.applications, 112.0)] {
        let plate = CGRect(x: center.x - width / 2, y: DMGLayout.labelY - 11, width: width, height: 22)
        let path = CGPath(roundedRect: plate, cornerWidth: 11, cornerHeight: 11, transform: nil)
        context.addPath(path)
        context.setFillColor(CGColor(srgbRed: 0.467, green: 0.467, blue: 0.475, alpha: 1))
        context.fillPath()
        // A hairline of light on top, like glass.
        context.addPath(CGPath(roundedRect: plate.insetBy(dx: 0.5, dy: 0.5), cornerWidth: 10.5, cornerHeight: 10.5,
                               transform: nil))
        context.setStrokeColor(CGColor(gray: 1, alpha: 0.16))
        context.setLineWidth(1)
        context.strokePath()
    }

    // Text, with AppKit in the same flipped context.
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
    func draw(_ text: String, font: NSFont, white: CGFloat, alpha: CGFloat, centerY: CGFloat, kern: CGFloat = 0) {
        let attributes: [NSAttributedString.Key: Any] = [
            .font: font, .foregroundColor: NSColor(white: white, alpha: alpha), .kern: kern,
        ]
        let string = NSAttributedString(string: text, attributes: attributes)
        let size = string.size()
        string.draw(at: CGPoint(x: (DMGLayout.width - size.width) / 2, y: centerY - size.height / 2))
    }
    let expanded = NSFont.systemFont(ofSize: 30, weight: .bold, width: .expanded)
    let rounded = NSFont(descriptor: NSFont.systemFont(ofSize: 13, weight: .medium).fontDescriptor.withDesign(.rounded)!,
                         size: 13)!
    let small = NSFont(descriptor: NSFont.systemFont(ofSize: 10, weight: .medium).fontDescriptor.withDesign(.rounded)!,
                       size: 10)!
    draw("Aeris", font: expanded, white: 0.97, alpha: 1, centerY: 58, kern: 0.5)
    draw("Drag Aeris into Applications", font: rounded, white: 1, alpha: 0.5, centerY: 92)
    if !version.isEmpty {
        draw("Version \(version)", font: small, white: 1, alpha: 0.26, centerY: DMGLayout.height - 24, kern: 0.4)
    }
    NSGraphicsContext.restoreGraphicsState()

    return context.makeImage()!
}

func write(_ image: CGImage, to url: URL, scale: Double) {
    let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
    // 72 dpi per point, so tiffutil pairs the two as 1x and 2x.
    let dpi = 72 * scale
    CGImageDestinationAddImage(destination, image, [kCGImagePropertyDPIWidth: dpi, kCGImagePropertyDPIHeight: dpi] as CFDictionary)
    guard CGImageDestinationFinalize(destination) else { fatalError("Couldn't write \(url.path)") }
}

write(render(scale: 1), to: outputFolder.appendingPathComponent("background.png"), scale: 1)
write(render(scale: 2), to: outputFolder.appendingPathComponent("background@2x.png"), scale: 2)
print("Wrote \(outputFolder.path)/background.png and background@2x.png")
