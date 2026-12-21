import BrowserCore
import DesignSystem
import Study
import SwiftUI
import WebKit

/// Plot an expression or both sides of an equation on equal-scale axes. The scrubber shows numeric substitutions.
struct EquationDesk: View {
    @Binding var expression: String
    @State private var x = 2.0
    @State private var radius = 10.0

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    TextField("y = x² − 4", text: $expression)
                        .font(.system(size: 18, design: .monospaced)).accessibilityLabel("Expression")
                    Menu("Examples") {
                        ForEach(["2x + 5 = 17", "x² − 5x + 6 = 0", "sin(x)", "y = 1/x", "sqrt(3² + 4²)"], id: \.self) { sample in
                            Button(sample) { expression = sample }
                        }
                    }.fixedSize()
                }
                Text("Use x, parentheses, + − × ÷ ^, pi, sqrt, abs, exp, ln, log, sin, cos or tan. Angles are in radians.")
                    .font(.caption).foregroundStyle(.secondary)
                if let formula = try? StudyExpression(expression) {
                    HStack {
                        Label(formula.isEquation ? "Left side" : "y", systemImage: "circle.fill").foregroundStyle(.teal)
                        if formula.isEquation { Label("Right side", systemImage: "circle.fill").foregroundStyle(.orange) }
                        Spacer()
                        Button { radius = min(1000, radius * 2) } label: { Image(systemName: "minus.magnifyingglass") }
                            .accessibilityLabel("Zoom out")
                        Button("Reset") { radius = 10; x = 2 }
                        Button { radius = max(0.125, radius / 2) } label: { Image(systemName: "plus.magnifyingglass") }
                            .accessibilityLabel("Zoom in")
                    }
                    plot(formula).frame(height: 296)
                    HStack {
                        Text("x =")
                        TextField("x", value: $x, format: .number).frame(width: 78)
                        Slider(value: $x, in: -radius...radius).accessibilityLabel("Value of x")
                        Text(StudyExpression.display(formula.value(at: x) ?? .nan)).monospacedDigit()
                    }
                    Divider()
                    Text("Worked steps").wispTitleFont(17)
                    ForEach(Array(formula.steps(at: x).enumerated()), id: \.offset) { i, step in
                        HStack(alignment: .firstTextBaseline) {
                            Text("\(i + 1)").foregroundStyle(.secondary).frame(width: 26)
                            Text(step).textSelection(.enabled)
                        }
                    }
                } else {
                    Text("Enter a single expression or equation in x. Write roots as sqrt(x) and powers as x^2.").foregroundStyle(.secondary)
                }
            }.padding(22).frame(maxWidth: 840).frame(maxWidth: .infinity)
        }.onChange(of: radius) { _, value in x = min(max(x, -value), value) }
    }

    private func plot(_ formula: StudyExpression) -> some View {
        Canvas { context, size in
            let mid = CGPoint(x: size.width / 2, y: size.height / 2)
            let scale = mid.x / radius
            guard scale > 0 else { return }
            let unit = pow(10, floor(log10(52 / scale)))
            let tick = unit * (unit * scale < 10 ? 5 : unit * scale < 24 ? 2 : 1)
            let spacing = scale * tick
            for vertical in [true, false] {
                let reach = vertical ? mid.x : mid.y
                let count = Int(reach / spacing)
                for index in -count...count {
                    let d = reach + Double(index) * spacing
                    var line = Path()
                    line.move(to: vertical ? CGPoint(x: d, y: 0) : CGPoint(x: 0, y: d))
                    line.addLine(to: vertical ? CGPoint(x: d, y: size.height) : CGPoint(x: size.width, y: d))
                    context.stroke(line, with: .color(.primary.opacity(index == 0 ? 0.5 : 0.09)))
                    if index != 0, d > 14, d < 2 * reach - 14, (spacing >= 38 || index.isMultiple(of: 2)) {
                        let label = StudyExpression.display(Double(vertical ? index : -index) * tick)
                        let point = vertical ? CGPoint(x: d, y: mid.y + 11) : CGPoint(x: mid.x - 15, y: d)
                        context.draw(Text(label).font(.system(size: 10)).foregroundColor(.secondary), at: point)
                    }
                }
            }
            for other in (formula.isEquation ? [false, true] : [false]) {
                let color: Color = other ? .orange : .teal
                var path = Path()
                var last: CGPoint?
                for px in stride(from: 0.0, through: size.width, by: max(0.6, size.width / 1100)) {
                    guard let y = formula.value(at: (px - mid.x) / scale, other: other),
                          abs(y * scale) < size.height * 2 else { last = nil; continue }
                    let point = CGPoint(x: px, y: mid.y - y * scale)
                    if let last, abs(point.y - last.y) < size.height { path.addLine(to: point) }
                    else { path.move(to: point) }
                    last = point
                }
                context.stroke(path, with: .color(color), lineWidth: 2.3)
                if abs(x) <= radius, let y = formula.value(at: x, other: other), abs(y * scale) <= mid.y {
                    let rect = CGRect(x: mid.x + x * scale - 4, y: mid.y - y * scale - 4, width: 8, height: 8)
                    context.fill(Path(ellipseIn: rect), with: .color(color))
                }
            }
        }.background(Color.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 12))
            .clipShape(RoundedRectangle(cornerRadius: 12)).accessibilityLabel("Graph of \(expression)")
    }
}

extension BrowserWindowModel {
    func graphSelection(_ web: WKWebView) {
        let space = spaceID
        let url = web.url
        Task {
            guard let selection = await SelectionReader.read(web), spaceID == space, web.url == url, canUseBoards else { return }
            study.equation = selection.text
            openBoard(.studentDesk)
        }
    }
}
