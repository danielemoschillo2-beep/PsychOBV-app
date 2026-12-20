import Foundation

/// Il Keychain sopravvive alla cancellazione dell'app. Senza questo controllo, chi toglie l'app e
/// la rimette trovava la schermata del codice di una vita precedente, senza più nessun dato
/// dietro, e sul telefono restavano la chiave e l'impronta del codice (passo 9 di `piano-1.0.md`).
///
/// Si pulisce **solo se il database non c'è**: chi aggiorna l'app, o la apre a telefono bloccato
/// (le preferenze allora non si leggono, l'esistenza del file sì), non perde mai la chiave.
enum FreshInstall {
    private static let seenKey = "install.seen"

    static func clearLeftovers() {
        let defaults = UserDefaults.standard
        guard !defaults.bool(forKey: seenKey) else { return }
        let support = URL.applicationSupportDirectory
        let manager = FileManager.default
        let hasData = manager.fileExists(atPath: support.appendingPathComponent("default.store").path)
            || manager.fileExists(atPath: support.appendingPathComponent("Da recuperare").path)
        if !hasData {
            KeychainService().delete()
            KeychainService(service: AppLock.codeStoreService, account: AppLock.codeStoreAccount).delete()
            KeychainService(service: AppLock.codeStoreService, account: AppLock.biometryStoreAccount).delete()
        }
        defaults.set(true, forKey: seenKey)
    }
}
