import SwiftUI
import WebKit

struct Tool: View {
    let page: WKWebView?
    let directory: URL
    @State private var status = ""
    var body: some View {
        VStack(spacing: 20) {
            Text("Spotify").font(.title2)
            HStack {
                command("previous track", "backward.fill")
                command("playpause", "playpause.fill")
                command("next track", "forward.fill")
            }
            Text(status)
        }
    }

    func command(_ action: String, _ icon: String) -> some View {
        Button {
            var error: NSDictionary?
            let source = "tell application id \"com.spotify.client\" to " + action
            NSAppleScript(source: source)?.executeAndReturnError(&error)
            status = error == nil ? "" : "Check Spotify and Automation access."
        } label: { Label(action, systemImage: icon).labelStyle(.iconOnly) }
    }
}
