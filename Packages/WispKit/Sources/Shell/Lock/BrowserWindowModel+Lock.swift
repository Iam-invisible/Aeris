import AppKit
import BrowserCore
import WebEngine

extension BrowserWindowModel {
    /// The lock this window is under right now: its Space's, or private windows' (nil when it has none).
    var lockKey: LockKey? {
        if isPrivate { return settings.settings.lock.lockPrivateWindows ? .privateWindows : nil }
        guard let space = currentSpace, space.isLocked else { return nil }
        return .space(space.id)
    }

    /// Whether the window shows the lock cover instead of its tabs.
    var isLockedOut: Bool { lockKey.map(AppLock.shared.isLocked) ?? false }

    /// Whether a Space's tabs are hidden: it's locked and not opened yet. Its tabs are left out of tab search too.
    func isSpaceHidden(_ id: UUID) -> Bool {
        spaces.first { $0.id == id }?.isLocked == true && AppLock.shared.isLocked(.space(id))
    }

    /// The cover's Unlock button, and switching to a locked Space: asks for Touch ID, then puts keys back on the page.
    func unlockWindow() {
        guard let key = lockKey, AppLock.shared.isLocked(key) else { return }
        let name = isPrivate ? "private windows" : "the \u{201C}\(currentSpace?.name ?? "")\u{201D} Space"
        Task { @MainActor in
            guard await AppLock.shared.unlock(key, name: name) else { return }
            if let webView = selectedController?.webView { hostWindow?.makeFirstResponder(webView) }
        }
    }

    /// The cover just came up: nothing floating stays over the hidden tabs and keys don't reach a hidden page.
    func coverForLock() {
        if commandBar.isPresented { dismissCommandBar() }
        closePeek()
        closeOverview()
        toolsMenu = nil
        find.isPresented = false
        hostWindow?.makeFirstResponder(nil)
        if let hostWindow { WispWebView.windowCovered(hostWindow) } // saved-password menus float above the cover
    }

    /// Saves the Space editor's changes. Turning a Space's lock off asks for Touch ID first (otherwise anyone could
    /// edit the lock away); turning it on leaves it open for now, since you're the one setting it.
    func saveSpaceLock(_ edited: Space, then save: @escaping @MainActor (Space) -> Void) {
        let wasLocked = settings.settings.spaces.first { $0.id == edited.id }?.isLocked == true
        if edited.isLocked, !wasLocked { AppLock.shared.open(.space(edited.id)) }
        guard wasLocked, !edited.isLocked else { return save(edited) }
        Task { @MainActor in
            var space = edited
            if await !AppLock.shared.confirmRemoving("the \u{201C}\(edited.name)\u{201D} Space") { space.isLocked = true }
            save(space)
        }
    }
}
