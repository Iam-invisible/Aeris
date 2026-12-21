import AppKit
import BrowserCore
import DesignSystem
import SwiftUI

/// A button that shows a shortcut and, once clicked, records the next key press as the new one. Escape
/// cancels and Delete removes the shortcut. While recording, a local key monitor catches every key press
/// before the menu bar sees it, so recording ⌘T doesn't open a tab (the view's `performKeyEquivalent` isn't
/// enough: inside SwiftUI the menu can get ⌘ keys first).
struct ShortcutRecorder: NSViewRepresentable {
    let shortcut: KeyShortcut?
    /// Called with the recorded shortcut (nil = removed).
    let onRecord: (KeyShortcut?) -> Void

    func makeNSView(context: Context) -> RecorderButton {
        let button = RecorderButton()
        button.onRecord = onRecord
        button.shortcut = shortcut
        return button
    }

    func updateNSView(_ button: RecorderButton, context: Context) {
        button.onRecord = onRecord
        button.shortcut = shortcut
    }

    final class RecorderButton: NSButton {
        var onRecord: (KeyShortcut?) -> Void = { _ in }
        var shortcut: KeyShortcut? { didSet { updateTitle() } }
        private var isRecording = false { didSet { updateTitle() } }
        /// Only exists while recording, so the recorder costs nothing the rest of the time.
        private var monitor: Any?

        init() {
            super.init(frame: .zero)
            // Wisp's look (a soft pill, tinted edge while recording) instead of macOS's bezel.
            isBordered = false
            wantsLayer = true
            focusRingType = .none
            font = .systemFont(ofSize: 12, weight: .medium)
            target = self
            action = #selector(startRecording)
            setAccessibilityHelp("Click, then press the new shortcut. Delete removes it, Escape cancels.")
            updateTitle()
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError("not used") }

        override var intrinsicContentSize: NSSize {
            NSSize(width: max(super.intrinsicContentSize.width + 20, 96), height: 24)
        }

        override func viewDidChangeEffectiveAppearance() {
            super.viewDidChangeEffectiveAppearance()
            updateLook()
        }

        private func updateLook() {
            effectiveAppearance.performAsCurrentDrawingAppearance {
                layer?.cornerRadius = 7
                layer?.cornerCurve = .continuous
                layer?.backgroundColor = NSColor.labelColor.withAlphaComponent(isRecording ? 0.03 : 0.065).cgColor
                layer?.borderWidth = isRecording ? 1.5 : 1
                layer?.borderColor = (isRecording ? NSColor.controlAccentColor
                                                  : NSColor.labelColor.withAlphaComponent(0.1)).cgColor
            }
        }

        @objc private func startRecording() {
            window?.makeFirstResponder(self)
            isRecording = true
            guard monitor == nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                guard let self, self.isRecording, event.window === self.window else { return event }
                self.record(event)
                return nil
            }
        }

        override var acceptsFirstResponder: Bool { true }

        override func resignFirstResponder() -> Bool {
            endRecording()
            return super.resignFirstResponder()
        }

        override func viewWillMove(toWindow newWindow: NSWindow?) {
            if newWindow == nil { endRecording() }
            super.viewWillMove(toWindow: newWindow)
        }

        override func performKeyEquivalent(with event: NSEvent) -> Bool {
            guard isRecording, event.type == .keyDown else { return super.performKeyEquivalent(with: event) }
            record(event)
            return true
        }

        override func keyDown(with event: NSEvent) {
            guard isRecording else { return super.keyDown(with: event) }
            record(event)
        }

        private func record(_ event: NSEvent) {
            let bare = event.modifierFlags.intersection([.command, .option, .control, .shift]).isEmpty
            if bare, event.keyCode == 53 { // Escape
                stop()
                return
            }
            if bare, event.keyCode == 51 || event.keyCode == 117 { // Delete, Forward Delete
                stop()
                onRecord(nil)
                return
            }
            guard let recorded = KeyShortcut(event: event) else { return }
            stop()
            onRecord(recorded)
        }

        private func stop() {
            endRecording()
            window?.makeFirstResponder(nil)
        }

        private func endRecording() {
            isRecording = false
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
        }

        private func updateTitle() {
            title = isRecording ? "Type shortcut" : (shortcut?.displayString ?? "None")
            contentTintColor = isRecording ? .controlAccentColor : (shortcut == nil ? .secondaryLabelColor : nil)
            updateLook()
            setAccessibilityLabel(isRecording ? "Recording shortcut" : "Shortcut: \(shortcut?.displayString ?? "none")")
            invalidateIntrinsicContentSize()
        }
    }
}
