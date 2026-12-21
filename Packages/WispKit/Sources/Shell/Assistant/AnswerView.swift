import AppKit
import BrowserCore
import DesignSystem
import SwiftUI

/// An assistant answer laid out like a well-set note: headings that stand out a little, lists with quiet
/// markers and hanging indents, quotes with a hairline, code in a soft box, and room between ideas. Every
/// piece still breezes in (`BreezeText`).
///
/// Why: the model writes Markdown, and shown as one run of text its bullets and headings read as a wall.
/// The blocks come from `AnswerBlocks` (BrowserCore), parsed again as the answer streams in.
struct AnswerView: View {
    let text: String
    /// The answer is still being written: pieces that appear sweep in. Answers already there don't replay
    /// when the panel reopens or scrolls.
    let isLive: Bool

    nonisolated static let fontSize: CGFloat = 13

    var body: some View {
        let blocks = AnswerBlocks.parse(text)
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(blocks.enumerated()), id: \.offset) { index, block in
                AnswerBlockView(block: block, isLive: isLive)
                    .padding(.top, index == 0 ? 0 : Self.gap(between: blocks[index - 1], and: block))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .textSelection(.enabled)
    }

    /// Lists stay together, headings get air above and sit close to what they introduce.
    static func gap(between previous: AnswerBlock, and next: AnswerBlock) -> CGFloat {
        switch (previous, next) {
        case (.heading, _): 5
        case (_, .heading): 14
        case (.bullet, .bullet), (.numbered, .numbered): 5
        default: 10
        }
    }

    /// Bold, italics, links and `code` from the model's Markdown, with code set in a soft monospaced chip.
    static func inline(_ text: String, size: CGFloat = fontSize) -> AttributedString {
        var string = (try? AttributedString(markdown: text,
                                            options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)))
            ?? AttributedString(text)
        for run in string.runs where run.inlinePresentationIntent?.contains(.code) == true {
            string[run.range].font = .system(size: size - 1, design: .monospaced)
            string[run.range].backgroundColor = Color.primary.opacity(0.08)
        }
        return string
    }
}

private struct AnswerBlockView: View {
    let block: AnswerBlock
    let isLive: Bool

    @Environment(\.answerFontSize) private var size

    var body: some View {
        switch block {
        case .heading(let text):
            breeze(text)
                .font(.system(size: size + 0.5, weight: .semibold))
                .foregroundStyle(.primary)
        case .paragraph(let text):
            breeze(text)
                .font(.system(size: size))
                .lineSpacing(2.5)
        case .bullet(let text, let depth):
            HStack(alignment: .firstTextBaseline, spacing: 7) {
                Text(depth == 0 ? "•" : "◦")
                    .font(.system(size: size, weight: .semibold))
                    .foregroundStyle(.tertiary)
                    .frame(width: 10, alignment: .center)
                breeze(text)
                    .font(.system(size: size))
                    .lineSpacing(2.5)
            }
            .padding(.leading, depth == 0 ? 2 : 18)
        case .numbered(let number, let text):
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("\(number).")
                    .font(.system(size: size - 0.5, weight: .medium).monospacedDigit())
                    .foregroundStyle(.secondary)
                    .frame(minWidth: 16, alignment: .trailing)
                breeze(text)
                    .font(.system(size: size))
                    .lineSpacing(2.5)
            }
        case .quote(let text):
            HStack(alignment: .top, spacing: 9) {
                Capsule().fill(Color.primary.opacity(0.18)).frame(width: 2.5)
                breeze(text)
                    .font(.system(size: size))
                    .lineSpacing(2.5)
                    .foregroundStyle(.secondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.leading, 2)
        case .code(let code):
            ScrollView(.horizontal) {
                BreezeText(code, animatesOnAppear: isLive)
                    .font(.system(size: size - 1.5, design: .monospaced))
                    .lineSpacing(2)
                    .padding(10)
            }
            .scrollIndicators(.never)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.primary.opacity(0.05)))
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.07), lineWidth: 1))
        case .divider:
            Rectangle().fill(Color.primary.opacity(0.08)).frame(height: 1).padding(.vertical, 2)
        }
    }

    private func breeze(_ text: String) -> BreezeText {
        BreezeText(AnswerView.inline(text, size: size), animatesOnAppear: isLive)
    }
}

extension EnvironmentValues {
    /// The size of the assistant's words: smaller in the discreet card.
    @Entry var answerFontSize: CGFloat = AnswerView.fontSize
}
