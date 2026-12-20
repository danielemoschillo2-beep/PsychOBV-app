import Foundation
import os

/// Wrapper di convenienza attorno a `Encryptor` per i campi opzionali dei modelli SwiftData.
/// Non propaga mai errori verso i modelli: un errore di decifratura (es. dato corrotto)
/// deve degradare a `nil`, mai far crashare l'app o esporre testo parziale.
enum EncryptedField {
    private static let logger = Logger(subsystem: "com.danielemoschillo.PsychOBV", category: "encryption")

    static func encrypt(_ plainText: String?) -> Data? {
        guard let plainText, !plainText.isEmpty else { return nil }
        do {
            return try Encryptor.shared.encrypt(plainText)
        } catch {
            logger.error("Cifratura fallita: \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }

    static func decrypt(_ ciphertext: Data?) -> String? {
        guard let ciphertext else { return nil }
        do {
            return try Encryptor.shared.decrypt(ciphertext)
        } catch {
            logger.error("Decifratura fallita: \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }
}
