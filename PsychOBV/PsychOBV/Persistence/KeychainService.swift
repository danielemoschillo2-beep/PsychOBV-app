import Foundation
import Security

enum KeychainError: Error {
    case unhandledError(status: OSStatus)
}

/// Salva e recupera la chiave di cifratura simmetrica nel Keychain.
/// `kSecAttrAccessibleWhenUnlockedThisDeviceOnly`: la chiave non lascia mai
/// questo dispositivo (niente iCloud Keychain) ed è leggibile solo a telefono sbloccato.
///
/// Lo usa anche il blocco dell'app, per l'impronta del codice (con un altro `service`).
struct KeychainService {
    private let service: String
    private let account: String

    init(service: String = "com.danielemoschillo.PsychOBV.encryption", account: String = "localDataKey") {
        self.service = service
        self.account = account
    }

    /// Salva sopra quello che c'è, senza cancellarlo prima: se il salvataggio non riesce, resta
    /// il valore vecchio (prima si perdeva, e col blocco dell'app voleva dire blocco spento).
    func saveKey(_ keyData: Data) throws {
        let identity: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        let values: [String: Any] = [
            kSecValueData as String: keyData,
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        ]
        var status = SecItemUpdate(identity as CFDictionary, values as CFDictionary)
        if status == errSecItemNotFound {
            status = SecItemAdd(identity.merging(values) { $1 } as CFDictionary, nil)
        }
        guard status == errSecSuccess else {
            throw KeychainError.unhandledError(status: status)
        }
    }

    func loadKey() throws -> Data? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound {
            return nil
        }
        guard status == errSecSuccess else {
            throw KeychainError.unhandledError(status: status)
        }
        return result as? Data
    }

    func delete() {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        SecItemDelete(query as CFDictionary)
    }
}
