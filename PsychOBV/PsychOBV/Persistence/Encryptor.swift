import Foundation
import CryptoKit

enum EncryptorError: Error {
    case encodingFailed
    case decodingFailed
}

/// Cifratura campo-per-campo (AES-256-GCM) per i testi liberi sensibili:
/// racconto del mattino, nota della sera, motivo dello scudo, obiettivo scritto dall'utente.
/// Livello aggiuntivo rispetto alla protezione file (Data Protection) applicata al database.
final class Encryptor {
    static let shared = Encryptor()

    /// Si legge dal Keychain la prima volta che serve e poi si tiene.
    private var key: SymmetricKey?

    private init() {}

    /// La chiave. **Una nuova si crea solo se il Keychain dice che non c'è**: fino al passo 9 di
    /// `piano-1.0.md` (novembre 2026) bastava un errore di lettura, come il telefono bloccato, per
    /// crearne una nuova al posto della vecchia, e tutti i testi già scritti non si leggevano
    /// più. Se il Keychain non risponde, adesso si lancia l'errore e si riprova alla prossima.
    private func currentKey() throws -> SymmetricKey {
        if let key { return key }
        let keychain = KeychainService()
        if let stored = try keychain.loadKey() {
            let loaded = SymmetricKey(data: stored)
            key = loaded
            return loaded
        }
        let created = SymmetricKey(size: .bits256)
        // Se non si riesce a salvarla non si usa: un testo cifrato con una chiave che al prossimo
        // avvio non c'è più sarebbe perso comunque.
        try keychain.saveKey(created.withUnsafeBytes { Data($0) })
        key = created
        return created
    }

    /// Una chiave nuova, al posto della vecchia (dopo «Cancella tutto»). I testi cifrati con la
    /// chiave di prima non si leggono più: per questo si chiama **solo dopo** aver cancellato
    /// tutti i dati della persona.
    func rotateKey() {
        let newKey = SymmetricKey(size: .bits256)
        let keyData = newKey.withUnsafeBytes { Data($0) }
        do {
            try KeychainService().saveKey(keyData)
            key = newKey
        } catch {
            // Se il Keychain non accetta la chiave nuova si tiene la vecchia: meglio che
            // cifrare con una chiave che al prossimo avvio non ci sarebbe più.
        }
    }

    func encrypt(_ plainText: String) throws -> Data {
        guard let plainData = plainText.data(using: .utf8) else {
            throw EncryptorError.encodingFailed
        }
        let sealedBox = try AES.GCM.seal(plainData, using: currentKey())
        guard let combined = sealedBox.combined else {
            throw EncryptorError.encodingFailed
        }
        return combined
    }

    func decrypt(_ data: Data) throws -> String {
        let sealedBox = try AES.GCM.SealedBox(combined: data)
        let decryptedData = try AES.GCM.open(sealedBox, using: currentKey())
        guard let plainText = String(data: decryptedData, encoding: .utf8) else {
            throw EncryptorError.decodingFailed
        }
        return plainText
    }
}
