import SwiftUI
import WebKit

struct Tool: View {
    let page: WKWebView?
    let directory: URL
    @State private var end: Date?
    @State private var minutes = 25
    var body: some View {
        VStack(spacing: 18) {
            if let end {
                TimelineView(.periodic(from: .now, by: 1)) { clock in
                    if clock.date >= end { Text("Time’s up") }
                    else { Text(timerInterval: clock.date...end, countsDown: true).monospacedDigit().font(.largeTitle) }
                }
                Button("End session") { self.end = nil }
            } else {
                Stepper("\(minutes) minutes", value: $minutes, in: 1...120)
                Button("Start studying") { end = .now.addingTimeInterval(Double(minutes * 60)) }
                Button("Take a five-minute break") { end = .now.addingTimeInterval(300) }
            }
        }
    }
}
