import BrowserCore
import Extensions
import DesignSystem
import SwiftUI

extension View {
    /// Shows the one-time "Add these extensions?" sheet when the importer has extensions ready to add.
    func extensionConfirmation(_ importer: BrowserImportModel) -> some View {
        sheet(isPresented: Binding(get: { if case .confirming = importer.extensionPhase { true } else { false } },
                                   set: { if !$0 { importer.cancelExtensions() } })) {
            if case .confirming(let prepared) = importer.extensionPhase {
                ImportedExtensionsSheet(prepared: prepared, confirm: importer.confirmExtensions,
                                        cancel: importer.cancelExtensions)
            }
        }
    }
}

/// Asks once for all the extensions being brought over, listing what each will be able to do.
struct ImportedExtensionsSheet: View {
    let prepared: [ExtensionsService.PreparedInstall]
    let confirm: () -> Void
    let cancel: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(prepared.count == 1 ? "Add this extension?" : "Add these \(prepared.count) extensions?")
                .font(.headline)
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(prepared, id: \.id) { install in
                        HStack(alignment: .top, spacing: 10) {
                            ExtensionIcon(image: install.icon(size: 32), size: 32)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(install.name).font(.system(size: 13, weight: .semibold))
                                let lines = install.permissionLines
                                Text(lines.isEmpty ? "Doesn't need any special access." : lines.joined(separator: " · "))
                                    .font(.system(size: 12))
                                    .foregroundStyle(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                }
            }
            .frame(maxHeight: 320)
            HStack {
                Spacer()
                Button("Cancel", action: cancel).keyboardShortcut(.cancelAction)
                Button(prepared.count == 1 ? "Add extension" : "Add all", action: confirm).buttonStyle(.wispPrimary).keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 460)
    }
}
