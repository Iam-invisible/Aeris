import AppKit
import BrowserCore
import DesignSystem
import SwiftUI

/// The slider: one bar per moment, as tall as it had tabs, with the days named underneath. Drag or click it, or use the
/// arrow keys (with ⌥, a day at a time).
///
/// Every moment gets the same width whatever the time between them, so nights take no room and the last day, which has
/// the most moments, gets the most space.
struct RewindTimeline: View {
    let marks: [RewindMark]
    let index: Int
    let select: (Int) -> Void
    @FocusState private var isFocused: Bool

    private static let barsHeight: CGFloat = 46
    private static let top: CGFloat = 10
    private static let labelsHeight: CGFloat = 20

    var body: some View {
        GeometryReader { area in
            let step = min(12, area.size.width / CGFloat(max(marks.count, 1)))
            let start = area.size.width - step * CGFloat(marks.count) // now is at the right edge
            Canvas { context, size in draw(in: &context, size: size, step: step, start: start) }
                .overlay(ScrubArea { x in
                    isFocused = true
                    select(Int(((x - start) / step).rounded(.down)))
                })
        }
        .frame(height: Self.top + Self.barsHeight + Self.labelsHeight)
        .focusable()
        .focusEffectDisabled()
        .focused($isFocused)
        .onKeyPress(keys: [.leftArrow, .rightArrow], phases: [.down, .repeat]) { press in
            let direction = press.key == .leftArrow ? -1 : 1
            select(press.modifiers.contains(.option) ? nextDay(direction) : index + direction)
            return .handled
        }
        .onAppear { isFocused = true }
        .accessibilityElement()
        .accessibilityLabel("Timeline")
        .accessibilityValue(marks.indices.contains(index) ? marks[index].date.formatted(RewindWording.moment) : "")
        .accessibilityAdjustableAction { direction in select(index + (direction == .increment ? 1 : -1)) }
    }

    private func draw(in context: inout GraphicsContext, size: CGSize, step: CGFloat, start: CGFloat) {
        let most = CGFloat(max(marks.map(\.tabCount).max() ?? 1, 1))
        let base = Self.top + Self.barsHeight
        let calendar = Calendar.current
        var day: DateComponents?
        var labelEnd: CGFloat = -.infinity
        let barWidth = max(step - 2, step * 0.6)
        var bars = Path()
        for (offset, mark) in marks.enumerated() {
            let x = start + CGFloat(offset) * step
            let height = 5 + (Self.barsHeight - 5) * CGFloat(mark.tabCount) / most
            bars.addRoundedRect(in: CGRect(x: x + (step - barWidth) / 2, y: base - height, width: barWidth, height: height),
                                cornerSize: CGSize(width: min(barWidth / 2, 2), height: min(barWidth / 2, 2)))
            let this = calendar.dateComponents([.year, .month, .day], from: mark.date)
            guard this != day else { continue }
            day = this
            let label = context.resolve(Text(Self.dayName(mark.date, calendar: calendar)).font(.system(size: 10.5)).foregroundStyle(.secondary))
            let width = label.measure(in: size).width
            let left = min(x, size.width - width)
            guard left > labelEnd + 10 else { continue }
            context.draw(label, at: CGPoint(x: left, y: base + 6), anchor: .topLeading)
            labelEnd = left + width
        }
        context.fill(bars, with: .color(.primary.opacity(0.2)))

        guard marks.indices.contains(index) else { return }
        let x = start + (CGFloat(index) + 0.5) * step
        context.fill(Path(roundedRect: CGRect(x: x - 1, y: 4, width: 2, height: base - 4), cornerRadius: 1), with: .color(WispPalette.ink))
        context.fill(Path(ellipseIn: CGRect(x: x - 5, y: 0, width: 10, height: 10)), with: .color(WispPalette.ink))
    }

    /// The first moment of the next day with any, or the last moment of the one before.
    private func nextDay(_ direction: Int) -> Int {
        guard marks.indices.contains(index) else { return index }
        let here = marks[index].date
        let range = direction > 0 ? Array(index..<marks.count) : Array((0...index).reversed())
        return range.first { !Calendar.current.isDate(marks[$0].date, inSameDayAs: here) } ?? range.last ?? index
    }

    /// "Today", "Yesterday", a weekday this week, else the date.
    static func dayName(_ date: Date, calendar: Calendar, long: Bool = false) -> String {
        if calendar.isDateInToday(date) { return "Today" }
        if calendar.isDateInYesterday(date) { return "Yesterday" }
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: date), to: calendar.startOfDay(for: .now)).day ?? 0
        if days < 7 { return date.formatted(.dateTime.weekday(long ? .wide : .abbreviated)) }
        return long ? date.formatted(.dateTime.weekday(.wide).month(.wide).day()) : date.formatted(.dateTime.month(.abbreviated).day())
    }
}

/// Reports where the pointer is while it's pressed. An AppKit view rather than a SwiftUI gesture, because empty space in
/// the window drags the window, and only an AppKit view can say "not here" (as `SidebarResizeHandle` does).
private struct ScrubArea: NSViewRepresentable {
    let moved: (CGFloat) -> Void

    func makeNSView(context: Context) -> ScrubView {
        let view = ScrubView()
        view.moved = moved
        return view
    }

    func updateNSView(_ view: ScrubView, context: Context) { view.moved = moved }

    final class ScrubView: NSView {
        var moved: (CGFloat) -> Void = { _ in }

        override var mouseDownCanMoveWindow: Bool { false }
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override func mouseDown(with event: NSEvent) { report(event) }
        override func mouseDragged(with event: NSEvent) { report(event) }
        private func report(_ event: NSEvent) { moved(convert(event.locationInWindow, from: nil).x) }
    }
}
