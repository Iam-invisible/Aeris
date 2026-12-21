import SwiftUI
import WebKit

struct Tool: View {
    let page: WKWebView?
    let directory: URL
    @State private var spaces: [String: UUID] = [:]
    @State private var name = ""
    @State private var error = ""
    private var file: URL { directory.appending(path: "spaces.json") }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Each Space opens in its own window with separate sign-ins.")
            TextField("Name a new Space", text: $name)
            Button("Create Space") {
                let key = name.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !key.isEmpty, spaces[key] == nil else { return }
                let id = UUID()
                do {
                    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                    var next = spaces
                    next[key] = id
                    try JSONEncoder().encode(next).write(to: file, options: .atomic)
                    spaces = next
                    name = ""
                    open(key, id)
                } catch { self.error = "Couldn’t save this Space." }
            }.disabled(name.isEmpty)
            Text(error)
            ForEach(spaces.keys.sorted(), id: \.self) { key in
                Button(key) { if let id = spaces[key] { open(key, id) } }
            }
        }.onAppear {
            if let data = try? Data(contentsOf: file) { spaces = (try? JSONDecoder().decode([String: UUID].self, from: data)) ?? [:] }
        }
    }

    private func open(_ title: String, _ id: UUID) {
        NotificationCenter.default.post(name: .init("WispOpenSpace"), object: id as NSUUID, userInfo: ["name": title])
    }
}
