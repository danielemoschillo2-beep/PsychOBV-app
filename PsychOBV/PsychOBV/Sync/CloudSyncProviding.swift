import Foundation

/// Contratto che un backend cloud (Supabase, Fase 8) dovrà rispettare per sincronizzare
/// i dati locali. Nessuna implementazione reale in questa fase — l'app resta locale-first
/// e funziona identicamente con o senza un provider attivo (specifica sezione 6).
protocol CloudSyncProviding {
    /// L'utente ha dato consenso esplicito alla sincronizzazione.
    var isEnabled: Bool { get }

    /// Invia le modifiche locali non ancora sincronizzate.
    func pushPendingChanges() async throws

    /// Scarica le modifiche remote più recenti.
    func pullRemoteChanges() async throws

    /// Cancella tutti i dati dell'utente sul backend cloud (diritto di cancellazione, specifica sezione 6).
    func deleteAllRemoteData(userID: UUID) async throws
}
