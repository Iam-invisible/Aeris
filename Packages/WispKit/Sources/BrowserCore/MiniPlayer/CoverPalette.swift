/// A color as three 0…1 channels.
public struct PaletteColor: Equatable, Sendable {
    public var red: Double
    public var green: Double
    public var blue: Double

    public init(red: Double, green: Double, blue: Double) {
        self.red = red
        self.green = green
        self.blue = blue
    }

    var brightness: Double { max(red, green, blue) }
    var saturation: Double {
        let high = brightness, low = min(red, green, blue)
        return high == 0 ? 0 : (high - low) / high
    }

    func distance(to other: PaletteColor) -> Double {
        let r = red - other.red, g = green - other.green, b = blue - other.blue
        return (r * r + g * g + b * b).squareRoot()
    }
}

/// Picks a few colors from a song's cover for the Aura player's drifting backdrop: the most vivid ones that
/// are far enough apart, then the cover's average to fill up, so a gray cover still gets a gentle aura.
///
/// Why here: it's plain arithmetic on a tiny thumbnail's pixels (the player shrinks the cover to 8×8 first),
/// so it's unit-tested and costs nothing.
public enum CoverPalette {
    /// `rgba` is 4 bytes per pixel. Returns up to `count` colors, vivid first.
    public static func colors(rgba: [UInt8], count: Int = 4) -> [PaletteColor] {
        var pixels: [PaletteColor] = []
        var index = 0
        while index + 3 < rgba.count {
            let alpha = Double(rgba[index + 3]) / 255
            if alpha > 0.5 {
                // Thumbnails come premultiplied; undo it so the colors are true.
                pixels.append(PaletteColor(red: Double(rgba[index]) / 255 / alpha,
                                           green: Double(rgba[index + 1]) / 255 / alpha,
                                           blue: Double(rgba[index + 2]) / 255 / alpha))
            }
            index += 4
        }
        guard !pixels.isEmpty else { return [] }

        let ranked = pixels.sorted { vividness($0) > vividness($1) }
        var picked: [PaletteColor] = []
        for color in ranked where picked.count < count {
            if picked.allSatisfy({ $0.distance(to: color) > 0.28 }) { picked.append(color) }
        }
        let average = PaletteColor(red: pixels.map(\.red).reduce(0, +) / Double(pixels.count),
                                   green: pixels.map(\.green).reduce(0, +) / Double(pixels.count),
                                   blue: pixels.map(\.blue).reduce(0, +) / Double(pixels.count))
        while picked.count < count {
            // Fill with darker and lighter takes on the average, so the mesh still has depth.
            let shade = picked.count.isMultiple(of: 2) ? 0.6 : 1.25
            picked.append(PaletteColor(red: min(1, average.red * shade), green: min(1, average.green * shade),
                                       blue: min(1, average.blue * shade)))
        }
        return picked
    }

    /// Bright, saturated colors make the best aura; near-black and near-white pixels the worst.
    private static func vividness(_ color: PaletteColor) -> Double {
        color.saturation * 0.7 + min(color.brightness, 1 - abs(color.brightness - 0.65)) * 0.3
    }
}
