import Assistant
import BrowserCore
import DesignSystem
import SwiftUI

/// Who answers the chat. Under the side panel's question field, with the small print of
/// where the words go. Private windows don't have the choice (their chat stays on the Mac).
struct ChatEngineFooter: View {
    let model: BrowserWindowModel

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if !model.isPrivate { ChatEnginePicker(model: model) }
            Text(model.chatEngine.footnote)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct ChatEnginePicker: View {
    let model: BrowserWindowModel

    var body: some View {
        WispMenuPicker("Chat answers from", selection: model.settings.binding(\.chatEngine),
                       options: ChatEngine.allCases, layout: .compact) { $0.displayName }
            .fixedSize()
    }
}

struct MissingChatClient {
    let instructions: String
    let button: String
    let link: String
}

extension ChatEngine {
    var missingClient: MissingChatClient? {
        switch self {
        case .chatGPT where !CodexCLI.isInstalled:
            MissingChatClient(instructions: CodexFailure.notInstalled.message, button: "Get Codex CLI",
                              link: "https://developers.openai.com/codex/cli/")
        case .claude where !ClaudeCode.isInstalled:
            MissingChatClient(instructions: "Install Claude Code and run “claude auth login” in Terminal to use your Claude plan.",
                              button: "Get Claude Code", link: "https://code.claude.com/docs/en/quickstart")
        default: nil
        }
    }
}

/// Where to get the selected provider's CLI, or choose another provider.
struct MissingChatClientView: View {
    let model: BrowserWindowModel
    let client: MissingChatClient

    var body: some View {
        VStack(spacing: 10) {
            WispIconView(.spark, size: 28).foregroundStyle(.secondary)
            Text(client.instructions)
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
            Button(client.button) {
                if let url = URL(string: client.link) { model.open(url) }
            }
            .buttonStyle(.wispPill)
            ChatEnginePicker(model: model)
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
