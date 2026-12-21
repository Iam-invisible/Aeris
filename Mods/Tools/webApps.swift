import BrowserCore
import SwiftUI
import WebKit

struct Tool: View {
    let page: WKWebView?
    let directory: URL
    @State private var message = ""
    @State private var name = ""
    var body: some View {
        VStack(spacing: 14) {
            TextField("App name", text: $name)
            Button("Create web app") {
                guard let url = page?.url, url.scheme == "https" else { message = "Open an HTTPS site first."; return }
                Task {
                    do {
                        let template = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString + ".app")
                        defer { try? FileManager.default.removeItem(at: template) }
                        let bin = template.appending(path: "Contents/MacOS/WebAppRunner")
                        try FileManager.default.createDirectory(at: bin.deletingLastPathComponent(), withIntermediateDirectories: true)
                        try Data(base64Encoded: runner)!.write(to: bin)
                        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: bin.path)
                        try Data(base64Encoded: runnerInfo)!.write(to: template.appending(path: "Contents/Info.plist"))
                        let app = WebApp(name: name, startURL: url)
                        let file = try await WebAppInstaller.install(app, icon: nil, template: template)
                        NSWorkspace.shared.activateFileViewerSelecting([file])
                    } catch { message = error.localizedDescription }
                }
            }.disabled(name.isEmpty)
            Text(message)
        }.onAppear { name = WebAppNaming.suggestedName(title: page?.title, host: page?.url?.host ?? "") }
    }
}
