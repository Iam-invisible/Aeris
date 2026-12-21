import BrowserCore
import Foundation
import Security

/// Proxy passwords, one generic-password item per proxy in the login Keychain (service "Wisp Proxy",
/// account = the proxy's id), so the settings file never holds them.
///
/// Reads run off the main thread: a development build re-signed since the item was saved gets a Keychain
/// prompt, and the window must not freeze behind it.
enum ProxyPasswords {
    static let service = "Wisp Proxy"

    /// The saved password, or nil if there's none (or the Keychain said no).
    nonisolated static func password(for id: UUID) async -> String? {
        await Task.detached(priority: .userInitiated) { () -> String? in
            var query = baseQuery(id)
            query[kSecReturnData as String] = true
            query[kSecMatchLimit as String] = kSecMatchLimitOne
            var result: CFTypeRef?
            guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
                  let data = result as? Data else { return nil }
            return String(data: data, encoding: .utf8)
        }.value
    }

    /// Saves (or with an empty password, deletes) the password for a proxy. Returns whether it worked.
    @discardableResult
    nonisolated static func save(_ password: String, for id: UUID) -> Bool {
        delete(id)
        guard !password.isEmpty else { return true }
        var item = baseQuery(id)
        item[kSecValueData as String] = Data(password.utf8)
        item[kSecAttrLabel as String] = "\(Brand.name) Proxy"
        item[kSecAttrDescription as String] = "A proxy password saved in \(Brand.name)"
        return SecItemAdd(item as CFDictionary, nil) == errSecSuccess
    }

    nonisolated static func delete(_ id: UUID) {
        SecItemDelete(baseQuery(id) as CFDictionary)
    }

    private nonisolated static func baseQuery(_ id: UUID) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service,
         kSecAttrAccount as String: id.uuidString]
    }
}
