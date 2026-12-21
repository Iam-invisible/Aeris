import Foundation

/// State of an in-progress Control-Tab cycle over recently-used tabs.
///
/// The order is frozen when Control-Tab is first pressed. Each further Tab moves the highlight, and
/// releasing Control commits `current`. So a quick tap goes back to the last tab, and holding goes further back.
public struct TabSwitcherState: Equatable, Sendable {
    public private(set) var order: [UUID]
    public private(set) var index: Int

    public init(order: [UUID]) {
        self.order = order
        self.index = 0
    }

    public mutating func advance(backward: Bool = false) {
        guard !order.isEmpty else { return }
        let step = backward ? -1 : 1
        index = ((index + step) % order.count + order.count) % order.count
    }

    public var current: UUID? { order.isEmpty ? nil : order[index] }
}
