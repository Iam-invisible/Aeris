import SwiftUI
import WebKit

struct Tool: View {
    let page: WKWebView?
    let directory: URL
    @State private var cards = [Card]()
    @State private var error = ""
    private var file: URL { directory.appending(path: "board.json") }
    struct Card: Codable, Equatable, Identifiable {
        var id = UUID()
        var text: String
        var point = CGPoint(x: 135, y: 90)
    }
    var body: some View {
        VStack {
            HStack {
                Button("Add note") { cards.append(Card(text: "")) }
                Button("Pin page") { cards.append(Card(text: page?.url?.absoluteString ?? "")) }.disabled(page?.url == nil)
            }
            Text(error)
            ScrollView([.horizontal, .vertical]) {
                ZStack(alignment: .topLeading) {
                    ForEach($cards) { $card in
                        VStack {
                            HStack {
                                Image(systemName: "hand.draw")
                                Spacer()
                                Button("Remove") { cards.removeAll { $0.id == card.id } }
                            }.contentShape(Rectangle()).gesture(DragGesture(coordinateSpace: .named("board")).onChanged {
                                card.point = CGPoint(x: max(115, min(2250, $0.location.x)), y: max(80, min(2300, $0.location.y)))
                            })
                            TextEditor(text: $card.text).frame(height: 90)
                        }.padding().frame(width: 220).background(.quaternary, in: .rect(cornerRadius: 10)).position(card.point)
                    }
                }.frame(width: 2400, height: 2400, alignment: .topLeading).coordinateSpace(name: "board")
            }
        }.onAppear {
            if let data = try? Data(contentsOf: file) { cards = (try? JSONDecoder().decode([Card].self, from: data)) ?? [] }
        }.onChange(of: cards) {
            do {
                try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                try JSONEncoder().encode(cards).write(to: file, options: .atomic)
            } catch { self.error = "Couldn’t save the board." }
        }
    }
}
