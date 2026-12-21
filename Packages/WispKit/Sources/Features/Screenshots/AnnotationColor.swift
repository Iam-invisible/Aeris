import CoreGraphics

/// An sRGB color for marks. A value type (not `NSColor`) so annotations stay `Sendable`, comparable and testable.
public struct AnnotationColor: Equatable, Hashable, Sendable, Identifiable {
    public var name: String
    public var red: Double
    public var green: Double
    public var blue: Double

    public init(name: String, red: Double, green: Double, blue: Double) {
        self.name = name
        self.red = red
        self.green = green
        self.blue = blue
    }

    public var id: String { name }

    /// The color at an opacity (the highlighter draws at about 40%).
    public func cgColor(alpha: Double = 1) -> CGColor {
        CGColor(srgbRed: red, green: green, blue: blue, alpha: alpha)
    }

    public static let red = AnnotationColor(name: "Red", red: 1.0, green: 0.0, blue: 0.0)
    public static let orange = AnnotationColor(name: "Orange", red: 1.0, green: 0.58, blue: 0.0)
    public static let yellow = AnnotationColor(name: "Yellow", red: 1.0, green: 0.85, blue: 0.0)
    public static let green = AnnotationColor(name: "Green", red: 0.20, green: 0.78, blue: 0.35)
    public static let blue = AnnotationColor(name: "Blue", red: 0.0, green: 0.48, blue: 1.0)
    public static let black = AnnotationColor(name: "Black", red: 0.0, green: 0.0, blue: 0.0)

    /// The swatches in the toolbar, in order.
    public static let palette: [AnnotationColor] = [.red, .orange, .yellow, .green, .blue, .black]
}
