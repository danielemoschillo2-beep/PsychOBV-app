import Foundation

/// Implementazione di default finché non c'è consenso esplicito dell'utente o non è
/// stato collegato Supabase (Fase 8): non fa nulla, l'app resta puramente locale.
/// Serve a garantire che il resto del codice possa già dipendere da `CloudSyncProviding`
/// senza dover essere riscritto quando il provider reale arriverà.
struct LocalOnlySyncProvider: CloudSyncProviding {
    var isEnabled: Bool { false }

    func pushPendingChanges() async throws {}

    func pullRemoteChanges() async throws {}

    func deleteAllRemoteData(userID: UUID) async throws {}
}
