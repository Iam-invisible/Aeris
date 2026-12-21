import BrowserCore
import DesignSystem
import SwiftUI

/// What a tab shows while its page plays in Wisp's video window: a quiet note and a way to bring it back.
struct VideoWindowNote: View {
    let model: BrowserWindowModel

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: "pip")
                .font(.system(size: 26, weight: .light))
                .foregroundStyle(.tertiary)
            Text("Playing in the video window")
                .wispTitleFont(14)
            Button("Bring it back") { model.returnVideoWindow(pause: false, select: true) }
                .buttonStyle(.wispSecondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(nsColor: .textBackgroundColor))
    }
}
