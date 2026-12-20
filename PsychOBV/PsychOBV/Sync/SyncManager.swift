import Foundation

/// Punto unico da cui il resto dell'app chiederà (in futuro) di sincronizzare.
/// Oggi usa sempre `LocalOnlySyncProvider`: non chiama né importa nulla di Supabase.
/// In Fase 8 basterà iniettare un `SupabaseSyncProvider` reale qui, senza toccare i chiamanti.
@MainActor
final class SyncManager {
    static let shared = SyncManager()

    private var provider: CloudSyncProviding

    private init(provider: CloudSyncProviding? = nil) {
        self.provider = provider ?? LocalOnlySyncProvider()
    }

    var isCloudSyncEnabled: Bool { provider.isEnabled }

    func syncIfNeeded() async {
        guard provider.isEnabled else { return }
        do {
            try await provider.pushPendingChanges()
            try await provider.pullRemoteChanges()
        } catch {
            // La sync silenziosa non deve mai interrompere l'uso dell'app: si riprova al prossimo giro.
        }
    }
}
