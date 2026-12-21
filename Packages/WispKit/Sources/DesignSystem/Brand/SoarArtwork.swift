import SwiftUI

/// Icon Composer's five cubic paths in back-to-front order. Keep the primary
/// and its leading edge on the same hinge so their shared tip never separates.
enum SoarFeather: Int, CaseIterable {
    case fourth, third, second, primary, edge

    var shade: Double {
        switch self {
        case .fourth: 181
        case .third: 185
        case .second: 189
        case .primary: 176
        case .edge: 228
        }
    }

    var points: [CGPoint] {
        let coordinates: [(Int, Int)] = switch self {
        case .fourth: [(241,692), (474,704), (634,727), (795,630), (697,791), (474,847), (295,817)]
        case .third: [(240,653), (413,616), (655,580), (858,447), (792,653), (512,741), (273,766)]
        case .second: [(228,617), (422,520), (630,459), (821,258), (788,505), (519,635), (257,714)]
        case .primary: [(202,575), (336,409), (543,348), (692,114), (685,363), (508,541), (271,667)]
        case .edge: [(357,860), (105,783), (95,561), (299,437), (424,361), (549,292), (692,114),
                     (664,289), (494,377), (374,519), (281,629), (275,733), (357,860)]
        }
        return coordinates.map { CGPoint(x: $0.0, y: $0.1) }
    }

    /// The wrist leads, the tips flex, and the trailing feathers follow a few
    /// frames later. A smaller second beat eases back to the exact resting shape.
    func position(_ point: CGPoint, phase: Double) -> CGPoint {
        guard phase > 0, phase < 1 else { return point }
        let x = point.x - 260, y = point.y - 670
        let span = min(1, hypot(x, y) / 710)
        let rank = Double(max(0, Self.primary.rawValue - rawValue))
        let t = min(1, max(0, (phase - rank * 0.029 - span * 0.047) / 0.86))
        let pulse = -sin(4 * .pi * t) * sin(.pi * t) * (1.75 - t * 1.45)
        let angle = pulse * (0.095 + 0.068 * span + 0.008 * rank)
        return CGPoint(x: 260 + x * cos(angle) - y * sin(angle),
                       y: 670 + x * sin(angle) + y * cos(angle))
    }

    func path(phase: Double) -> Path {
        let p = points.map { position($0, phase: phase) }
        var result = Path()
        result.move(to: p[0])
        for i in stride(from: 1, to: p.count, by: 3) {
            result.addCurve(to: p[i+2], control1: p[i], control2: p[i+1])
        }
        result.closeSubpath()
        return result
    }
}

/// A single finite interpolation drives all feathers. No display timer runs at rest.
struct SoarArtwork: View, Animatable {
    nonisolated var phase: Double
    let badge: Bool
    let size: CGFloat

    nonisolated var animatableData: Double {
        get { phase }
        set { phase = newValue }
    }

    var body: some View {
        let scale = size / 1024
        ZStack {
            if badge {
                let tile = RoundedRectangle(cornerRadius: 232 * scale, style: .continuous)
                tile.fill(LinearGradient(colors: [Color(.displayP3, red: 0.404, green: 0.624, blue: 0.835),
                                                 Color(.displayP3, red: 0.671, green: 0.871, blue: 1)],
                                         startPoint: .top, endPoint: .bottom))
                    .overlay(tile.strokeBorder(.white.opacity(0.35), lineWidth: 6 * scale))
            }
            ForEach(SoarFeather.allCases, id: \.self) { feather in
                let path = feather.path(phase: phase).applying(CGAffineTransform(scaleX: scale, y: scale))
                if badge {
                    path.fill(LinearGradient(colors: [.white, Color(white: feather.shade / 255)],
                                             startPoint: .top, endPoint: .bottom))
                        .overlay(path.stroke(.white.opacity(0.76), lineWidth: 3 * scale))
                        .shadow(color: .black.opacity(0.18), radius: 12 * scale, y: 10 * scale)
                } else {
                    path.fill(.foreground).opacity(feather == .edge ? 1 : 0.78)
                }
            }
        }
        .frame(width: size, height: size)
    }
}
