import BrowserCore
import DesignSystem
import SwiftUI

/// What a locked Space or private window shows instead of its tabs: a lock, Unlock, and (in a regular window) the
/// other Spaces to go to instead. Over everything, sidebar included, like the panic cover.
struct LockCoverView: View {
    let model: BrowserWindowModel

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: "lock.fill")
                .font(.system(size: 26, weight: .regular))
                .foregroundStyle(.secondary)
            Text(title)
                .wispTitleFont(17)
                .multilineTextAlignment(.center)
            Text("Use Touch ID or your Mac's password to see \(model.isPrivate ? "their" : "its") tabs.")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
            Button {
                model.unlockWindow()
            } label: {
                Label("Unlock", systemImage: "touchid")
                    .fixedSize()
            }
            .buttonStyle(.wispPrimary)
            .keyboardShortcut(.defaultAction)
            .disabled(AppLock.shared.isAsking)
            let others = model.spaces.filter { $0.id != model.spaceID }
            if !others.isEmpty {
                VStack(spacing: 6) {
                    Text("Or go to")
                        .font(.system(size: 11))
                        .foregroundStyle(.tertiary)
                    HStack(spacing: 6) {
                        ForEach(others) { space in
                            Button { model.switchSpace(to: space.id) } label: {
                                HStack(spacing: 5) {
                                    SpaceIconView(space.icon, size: 11)
                                    Text(space.name).lineLimit(1)
                                    if space.isLocked, AppLock.shared.isLocked(.space(space.id)) {
                                        Image(systemName: "lock.fill").font(.system(size: 8)).foregroundStyle(.tertiary)
                                    }
                                }
                                .font(.system(size: 12))
                                .padding(.horizontal, 10)
                                .frame(height: 26)
                                .background(Capsule().fill(Color.primary.opacity(0.06)))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(.top, 10)
            }
        }
        .padding(40)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(WindowBackdrop(theme: model.theme))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title)
    }

    private var title: String {
        if model.isPrivate { return "Private windows are locked" }
        return "\(model.currentSpace?.name ?? "This Space") is locked"
    }
}
