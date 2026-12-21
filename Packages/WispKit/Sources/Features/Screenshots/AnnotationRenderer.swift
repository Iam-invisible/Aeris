import CoreGraphics
import CoreText
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Draws marks with Core Graphics. The editor's canvas and the export both use it, so what you see is
/// exactly what gets copied or saved, and the export is composited at the image's full resolution
/// (never a screenshot of the window).
public enum AnnotationRenderer {
    /// Draws marks into a context whose coordinates are image pixels with a top-left origin (y grows down).
    public static func draw(_ annotations: [Annotation], in context: CGContext) {
        for annotation in annotations {
            draw(annotation, in: context)
        }
    }

    /// The capture with its marks burned in, the same pixel size as `image`.
    public static func render(_ image: CGImage, annotations: [Annotation]) -> CGImage? {
        let width = image.width
        let height = image.height
        let space: CGColorSpace = if let own = image.colorSpace, own.model == .rgb { own }
            else { CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB() }
        guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        context.translateBy(x: 0, y: CGFloat(height))
        context.scaleBy(x: 1, y: -1)
        draw(annotations, in: context)
        return context.makeImage()
    }

    /// PNG bytes for an image (for the pasteboard, Save and Share).
    public static func pngData(_ image: CGImage) -> Data? {
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil)
        else { return nil }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return data as Data
    }

    // MARK: - Shapes

    private static func draw(_ annotation: Annotation, in context: CGContext) {
        let color = annotation.color.cgColor(alpha: annotation.alpha)
        context.saveGState()
        defer { context.restoreGState() }
        context.setStrokeColor(color)
        context.setFillColor(color)
        context.setLineWidth(annotation.size)
        context.setLineCap(.round)
        context.setLineJoin(.round)

        switch annotation.shape {
        case .pen(let points), .highlighter(let points):
            context.addPath(smoothPath(through: points))
            context.strokePath()
        case .arrow(let start, let end):
            drawArrow(from: start, to: end, width: annotation.size, in: context)
        case .rectangle(let rect):
            context.setLineCap(.square)
            context.setLineJoin(.miter)
            context.stroke(rect.standardized)
        case .text(let string, let origin):
            drawText(string, at: origin, size: annotation.size, color: color, in: context)
        }
    }

    /// A curve through the midpoints of the samples, so quick strokes don't look jagged. A single point
    /// becomes a dot (a zero-length line with round caps).
    static func smoothPath(through points: [CGPoint]) -> CGPath {
        let path = CGMutablePath()
        guard let first = points.first else { return path }
        path.move(to: first)
        guard points.count > 1 else {
            path.addLine(to: first)
            return path
        }
        if points.count == 2 {
            path.addLine(to: points[1])
            return path
        }
        for index in 1..<(points.count - 1) {
            let point = points[index]
            let next = points[index + 1]
            let mid = CGPoint(x: (point.x + next.x) / 2, y: (point.y + next.y) / 2)
            path.addQuadCurve(to: mid, control: point)
        }
        path.addLine(to: points[points.count - 1])
        return path
    }

    private static func drawArrow(from start: CGPoint, to end: CGPoint, width: CGFloat, in context: CGContext) {
        let angle = atan2(end.y - start.y, end.x - start.x)
        let length = hypot(end.x - start.x, end.y - start.y)
        let headLength = min(max(width * 4, 12), length * 0.6)
        let spread = CGFloat.pi / 7
        let left = CGPoint(x: end.x - headLength * cos(angle - spread), y: end.y - headLength * sin(angle - spread))
        let right = CGPoint(x: end.x - headLength * cos(angle + spread), y: end.y - headLength * sin(angle + spread))
        // Stop the shaft inside the head so the round cap doesn't poke through the tip.
        let shaftEnd = CGPoint(x: end.x - headLength * 0.7 * cos(angle), y: end.y - headLength * 0.7 * sin(angle))
        context.move(to: start)
        context.addLine(to: shaftEnd)
        context.strokePath()
        context.move(to: end)
        context.addLine(to: left)
        context.addLine(to: right)
        context.closePath()
        context.fillPath()
    }

    private static func drawText(_ string: String, at origin: CGPoint, size: CGFloat, color: CGColor,
                                 in context: CGContext) {
        let font = textFont(size: size)
        let attributes: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): color,
        ]
        let ascent = CTFontGetAscent(font)
        let lineHeight = ascent + CTFontGetDescent(font) + CTFontGetLeading(font)
        // The context is y-down, so flip the glyphs back upright.
        context.textMatrix = CGAffineTransform(scaleX: 1, y: -1)
        for (index, lineText) in string.components(separatedBy: .newlines).enumerated() {
            let line = CTLineCreateWithAttributedString(NSAttributedString(string: lineText, attributes: attributes))
            context.textPosition = CGPoint(x: origin.x, y: origin.y + ascent + CGFloat(index) * lineHeight)
            CTLineDraw(line, context)
        }
    }

    /// The bold system font text marks use (the editor's text field uses the same one).
    static func textFont(size: CGFloat) -> CTFont {
        CTFontCreateUIFontForLanguage(.emphasizedSystem, size, nil) ?? CTFontCreateWithName("Helvetica-Bold" as CFString, size, nil)
    }
}
