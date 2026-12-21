// Legacy Breeze artwork. Edit App/Resources/AppIcon.icon directly for the current Aeris wing.
//
// The icon is a breeze on black: three soft gusts of white air (top and middle curl up, bottom curls down), like
// the brand mark, with a white aura. It's rendered here, not drawn by hand: each gust is a band of ~1000 wide,
// faint fibers (denser in the middle) that drifts and turns a little, fades in from its tail, frays and narrows
// into its curl, then gets blurred twice and a white glow, so it reads as air rather than string. The random numbers are seeded, so every run makes the
// same picture.
//
// The image is one non-glass layer on a near-black fill, so Xcode keeps it photographic on macOS 26 (and
// still makes the dark, tinted and clear versions) and makes a flat AppIcon.icns for macOS 15.
//
// The curls (minus `nudge`) must match `WispGlyph` in Packages/WispKit/Sources/DesignSystem/Brand/WispMark.swift.
// Usage (compiled, because the interpreter is slow at ~800k strokes):
//   swiftc -O Tools/make-icon.swift -o /tmp/make-icon && /tmp/make-icon /tmp/Breeze.icon
import CoreGraphics
import CoreImage
import Foundation
import ImageIO
import UniformTypeIdentifiers

guard CommandLine.arguments.count == 2 else {
    print("Specify a new output path for the legacy Breeze icon.")
    exit(64)
}
let out = URL(fileURLWithPath: CommandLine.arguments[1])
let assets = out.appendingPathComponent("Assets")
guard !FileManager.default.fileExists(atPath: out.path) else {
    print("Output already exists.")
    exit(73)
}
try! FileManager.default.createDirectory(at: assets, withIntermediateDirectories: true)

let size = 1024
typealias Point = (x: Double, y: Double)

// MARK: Paths (unit square, y down; cubic segments: start, control, control, end)

/// Aeris's breeze: three gusts in from the left, like the original wind mark. The top one curls up, the long middle
/// one curls up into an open hook, the bottom one curls down. Together they fill most of the icon.
let top: [[Point]] = [
    [(0.03, 0.37), (0.24, 0.31), (0.42, 0.36), (0.54, 0.33)],
    [(0.54, 0.33), (0.63, 0.30), (0.65, 0.20), (0.57, 0.18)],
    [(0.57, 0.18), (0.51, 0.17), (0.48, 0.23), (0.52, 0.26)],
]
let middle: [[Point]] = [
    [(0.0, 0.53), (0.26, 0.45), (0.50, 0.60), (0.72, 0.58)],
    [(0.72, 0.58), (0.86, 0.57), (0.93, 0.48), (0.89, 0.40)],
    [(0.89, 0.40), (0.85, 0.32), (0.75, 0.32), (0.72, 0.38)],
    [(0.72, 0.38), (0.70, 0.43), (0.74, 0.47), (0.78, 0.45)],
]
let bottom: [[Point]] = [
    [(0.05, 0.73), (0.26, 0.67), (0.46, 0.72), (0.58, 0.74)],
    [(0.58, 0.74), (0.68, 0.76), (0.70, 0.86), (0.62, 0.87)],
    [(0.62, 0.87), (0.56, 0.88), (0.54, 0.82), (0.58, 0.80)],
]
/// Moves everything up (`lift`) and left (`nudge`) so the breeze sits in the middle of the icon.
let lift = 0.0
let nudge = 0.035

// MARK: Helpers

/// Seeded random numbers (an LCG is plenty for scattering filaments).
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
var random = Random(state: 0x5749_5350)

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
        points.append((raw[j].x + (raw[j + 1].x - raw[j].x) * f - nudge, raw[j].y + (raw[j + 1].y - raw[j].y) * f - lift))
    }
    let normals: [Point] = (0...count).map { k in
        let a = points[max(k - 1, 0)], b = points[min(k + 1, count)]
        let dx = b.x - a.x, dy = b.y - a.y, l = max(hypot(dx, dy), 1e-9)
        return (-dy / l, dx / l)
    }
    return (points, normals)
}

// MARK: Smoke

let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!
let context = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0, space: sRGB,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
context.translateBy(x: 0, y: CGFloat(size))
context.scaleBy(x: 1, y: -1)
context.setBlendMode(.plusLighter)
context.setLineCap(.round)

/// One gust: a soft band of air `maxHalf` px wide at its widest that turns `twistTurns` times along the way.
/// Wide, faint, blurred fibers (most near the middle of the band) make it read as moving air, not string.
func drawWisp(_ segments: [[Point]], filaments: Int, strength: Double, maxHalf: Double,
              twistTurns: Double, twistPhase: Double) {
    let steps = 700
    let (points, normals) = resample(segments, count: steps)
    for _ in 0..<filaments {
        // Where this filament sits across the ribbon (and a little in front or behind).
        let across = max(-1.2, min(1.2, random.gaussian() * 0.5))
        let depth = random.next() * 2 - 1
        let jitter = random.gaussian() * 0.12
        let f0 = 0.6 + random.next() * 1.4, p0 = random.next() * 6.28
        let f1 = 2 + random.next() * 4, p1 = random.next() * 6.28
        let f2 = 10 + random.next() * 16, p2 = random.next() * 6.28
        let start = random.next() * 0.03, end = 0.96 + random.next() * 0.04
        let width = 1.5 + random.next() * 4.5
        let brightness = 0.3 + random.next() * 0.7
        var previous: CGPoint?
        for k in 0...steps {
            let t = Double(k) / Double(steps)
            guard t >= start, t <= end else { previous = nil; continue }
            // Thickens along the way, then narrows again into the curl's tip.
            let half = (maxHalf * (0.8 + 0.2 * smoothstep(0, 0.55, t))) * (1 - 0.6 * smoothstep(0.75, 1, t)) / Double(size)
            let angle = twistPhase + twistTurns * 6.28 * pow(t, 0.9)
            let drift = across + 0.22 * sin(f0 * t * 6.28 + p0)
            let projected = drift * cos(angle) + 0.18 * depth * sin(angle)
            // Older smoke (further along) frays more.
            let fray = (0.05 + 0.22 * pow(t, 2)) * (sin(f1 * t * 6.28 + p1) * 0.6 + sin(f2 * t * 6.28 + p2) * 0.4 + jitter)
            let offset = half * (projected + fray)
            let p = points[k], n = normals[k]
            let current = CGPoint(x: (p.x + n.x * offset) * Double(size), y: (p.y + n.y * offset) * Double(size))
            if let previous {
                let fade = pow(smoothstep(start, start + 0.3, t), 1.6) * (1 - smoothstep(end - 0.07, end, t))
                let alpha = 0.0033 * strength * brightness * fade * (1 - 0.2 * t)
                context.setStrokeColor(CGColor(srgbRed: 0.96, green: 0.98, blue: 1.0, alpha: alpha))
                context.setLineWidth(width)
                context.move(to: previous)
                context.addLine(to: current)
                context.strokePath()
            }
            previous = current
        }
    }
}

drawWisp(top, filaments: 900, strength: 0.85, maxHalf: 38, twistTurns: 0.7, twistPhase: 0.3)
drawWisp(middle, filaments: 1300, strength: 1, maxHalf: 50, twistTurns: 0.9, twistPhase: 0.2)
drawWisp(bottom, filaments: 900, strength: 0.85, maxHalf: 38, twistTurns: 0.7, twistPhase: 0.5)

// MARK: Glow

let filamentsImage = CIImage(cgImage: context.makeImage()!)
func blurred(_ sigma: Double) -> CIImage {
    filamentsImage.clampedToExtent().applyingGaussianBlur(sigma: sigma).cropped(to: filamentsImage.extent)
}
/// Scales premultiplied color and alpha, so it tints and dims together.
func tinted(_ image: CIImage, _ r: Double, _ g: Double, _ b: Double, _ a: Double) -> CIImage {
    image.applyingFilter("CIColorMatrix", parameters: [
        "inputRVector": CIVector(x: r * a, y: 0, z: 0, w: 0), "inputGVector": CIVector(x: 0, y: g * a, z: 0, w: 0),
        "inputBVector": CIVector(x: 0, y: 0, z: b * a, w: 0), "inputAVector": CIVector(x: 0, y: 0, z: 0, w: a),
    ])
}
func adding(_ a: CIImage, _ b: CIImage) -> CIImage {
    a.applyingFilter("CIAdditionCompositing", parameters: [kCIInputBackgroundImageKey: b])
}
let haze = tinted(blurred(56), 0.94, 0.97, 1.0, 1.6)    // white aura, far
let glow = tinted(blurred(18), 1, 1, 1, 0.6)           // white aura, near
let smoke = adding(tinted(blurred(1.2), 1, 1, 1, 0.75), tinted(blurred(4), 1, 1, 1, 0.45))
let combined = adding(adding(haze, glow), smoke)
let rendered = CIContext(options: [.workingColorSpace: sRGB])
    .createCGImage(combined, from: filamentsImage.extent, format: .RGBA8, colorSpace: sRGB)!

let png = assets.appendingPathComponent("wisp.png")
let destination = CGImageDestinationCreateWithURL(png as CFURL, UTType.png.identifier as CFString, 1, nil)!
CGImageDestinationAddImage(destination, rendered, nil)
guard CGImageDestinationFinalize(destination) else { fatalError("Couldn't write \(png.path)") }

// MARK: Icon Composer document

/// An sRGB hex color as Icon Composer's "display-p3:r,g,b,a" string.
func p3(_ hex: UInt32) -> String {
    let srgb = CGColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                       blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    let converted = srgb.converted(to: CGColorSpace(name: CGColorSpace.displayP3)!, intent: .defaultIntent, options: nil)!
    let c = converted.components!.map { String(format: "%.5f", min(max($0, 0), 1)) }
    return "display-p3:\(c[0]),\(c[1]),\(c[2]),\(c[3])"
}

let icon: [String: Any] = [
    // Black, lifted a touch at the top so the icon has depth next to others in the Dock.
    "fill-specializations": [
        ["value": ["linear-gradient": [p3(0x16191D), p3(0x000000)]]],
    ],
    "groups": [
        [
            "layers": [
                [
                    "blend-mode": "normal",
                    "fill": "none",
                    "glass": false,
                    "image-name": "wisp.png",
                    "name": "Aeris",
                    "opacity": 1,
                    "position": ["scale": 1, "translation-in-points": [0, 0]],
                ],
            ],
            "shadow": ["kind": "neutral", "opacity": 0],
            "translucency": ["enabled": false, "value": 0],
        ],
    ],
    "supported-platforms": ["circles": ["watchOS"], "squares": "shared"],
]
let json = try! JSONSerialization.data(withJSONObject: icon, options: [.prettyPrinted, .sortedKeys])
try! json.write(to: out.appendingPathComponent("icon.json"))
print("Wrote \(out.path)")
