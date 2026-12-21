import BrowserCore
import CryptoKit
import Foundation
import Security

/// The password vault's key, kept as a generic-password item in the user's login Keychain (service
/// "Wisp Passwords"). Created the first time a password is saved. macOS ties access to the app's code
/// signature, so another app asking for it gets a Keychain prompt; unsigned development builds get one after
/// each rebuild too ("Always Allow").
public enum VaultKey {
    public enum Failure: Error, Equatable {
        /// The user turned down the Keychain prompt, or the Keychain is locked.
        case denied
        case keychain(OSStatus)
    }

    static let service = "Wisp Passwords"
    static let account = "vault key"

    /// Reads the key, creating it if `create` and there's none yet.
    public static func keychain(create: Bool = true) throws -> SymmetricKey {
        var query = baseQuery
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        switch status {
        case errSecSuccess:
            guard let data = result as? Data, data.count == 32 else { throw Failure.keychain(errSecDecode) }
            return SymmetricKey(data: data)
        case errSecItemNotFound where create:
            let key = SymmetricKey(size: .bits256)
            var item = baseQuery
            item[kSecValueData as String] = key.withUnsafeBytes { Data($0) }
            item[kSecAttrLabel as String] = "\(Brand.name) Passwords"
            item[kSecAttrDescription as String] = "Encrypts the passwords saved in \(Brand.name)"
            let added = SecItemAdd(item as CFDictionary, nil)
            guard added == errSecSuccess else { throw failure(added) }
            return key
        default:
            throw failure(status)
        }
    }

    private static var baseQuery: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service,
         kSecAttrAccount as String: account]
    }

    private static func failure(_ status: OSStatus) -> Failure {
        switch status {
        case errSecUserCanceled, errSecAuthFailed, errSecInteractionNotAllowed: .denied
        default: .keychain(status)
        }
    }
}
