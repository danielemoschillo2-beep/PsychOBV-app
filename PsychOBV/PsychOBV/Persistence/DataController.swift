import Foundation
import Observation
import SwiftData
import os

/// Punto unico di accesso al database locale. Locale-first: nessuna dipendenza dal cloud.
/// Gli aggangi per la sincronizzazione futura (Fase 8) restano fuori da questo file,
/// in `Sync/`, cosicché qui non cambierà nulla quando la sync verrà attivata.
///
/// **Se il database non si apre** (passo 5 di `piano-1.0.md`, 4 novembre 2026) l'app non si
/// chiude più: sotto c'è un database vuoto in memoria, solo perché le schermate abbiano qualcosa,
/// e al posto dell'app si vede la schermata di recupero (`DataRecoveryView`), con «Riprova» e
/// «Ricomincia da capo». Ricominciando, i dati di prima **non si cancellano**: i file si spostano
/// in `Application Support/Da recuperare/`, cifrati come sono, e la chiave resta nel Keychain.
/// Così una versione futura può provare a recuperarli.
///
/// Un caso da non confondere: con il telefono bloccato iOS non lascia leggere il database (è
/// protetto, vedi sotto). Se l'app partisse in quel momento non lo aprirebbe, ma non è rotto: per
/// questo si riprova da soli appena il telefono si sblocca e ogni volta che l'app torna davanti,
/// prima che la persona possa toccare qualcosa.
@MainActor
@Observable
final class DataController {
    static let shared = DataController()

    /// Il database dell'app; se quello vero non si apre, uno vuoto in memoria.
    private(set) var container: ModelContainer
    /// I dati non si sono aperti: si vede la schermata di recupero. `nil` = tutto bene.
    private(set) var problem: String?

    @ObservationIgnored private static let logger = Logger(subsystem: "com.danielemoschillo.PsychOBV", category: "persistence")

    private init() {
        switch Self.openStore() {
        case .success(let container):
            self.container = container
        case .failure(let error):
            Self.logger.error("Il database non si apre: \(String(describing: error), privacy: .public)")
            self.container = Self.emptyContainer()
            self.problem = String(describing: error)
        }
    }

    // MARK: - Aprire

    private static var schema: Schema { Schema(versionedSchema: CurrentSchema.self) }

    /// Il file del database, sempre lo stesso: `Application Support/default.store`.
    private static var configuration: ModelConfiguration {
        ModelConfiguration(schema: schema, isStoredInMemoryOnly: false)
    }

    private static func openStore() -> Result<ModelContainer, Error> {
        #if DEBUG
        // `-debugBrokenStore YES`: fa finta che il database non si apra, per vedere la schermata
        // di recupero senza rompere niente. «Ricomincia» qui non sposta file.
        if DebugSettings.simulatesBrokenStore {
            return .failure(DebugBrokenStore())
        }
        #endif
        do {
            let container = try ModelContainer(for: schema, migrationPlan: AppMigrationPlan.self,
                                               configurations: [configuration])
            applyFileProtection(container: container)
            return .success(container)
        } catch {
            return .failure(error)
        }
    }

    /// Un database vuoto, solo in memoria. Se non si apre nemmeno questo il telefono non ha più
    /// memoria per niente, e l'app non può andare avanti.
    private static func emptyContainer() -> ModelContainer {
        do {
            return try ModelContainer(for: schema, configurations: [ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)])
        } catch {
            fatalError("Nemmeno un database in memoria: \(error)")
        }
    }

    // MARK: - Recupero

    /// «Riprova», e i tentativi da soli (telefono sbloccato, app di nuovo davanti).
    /// - Returns: `true` se adesso i dati si aprono.
    @discardableResult
    func retry() -> Bool {
        guard problem != nil else { return true }
        switch Self.openStore() {
        case .success(let container):
            self.container = container
            problem = nil
            Self.logger.info("Il database si è aperto al nuovo tentativo")
            return true
        case .failure(let error):
            problem = String(describing: error)
            return false
        }
    }

    /// «Ricomincia da capo»: si riprova un'ultima volta; se ancora non si apre, i file vecchi
    /// vanno da parte (non si cancellano) e si parte con un database nuovo, come la prima volta.
    func startOver() {
        if retry() { return }
        #if DEBUG
        if DebugSettings.simulatesBrokenStore {
            DebugSettings.simulatesBrokenStore = false
            retry()
            return
        }
        #endif
        Self.setAsideStore()
        // Come dopo «Cancella tutto»: tornano le cose «viste una volta sola», il blocco si toglie
        // e i promemoria della vita di prima non arrivano più. La chiave di cifratura invece
        // resta: senza di lei i dati messi da parte non si leggerebbero più.
        DataReset.rememberedKeys.forEach(UserDefaults.standard.removeObject(forKey:))
        AppLock.shared.disable()
        Task { await NotificationManager.cancelAll() }
        retry()
    }

    /// «Cancella tutto» mentre i dati non si aprono (da «Ho dimenticato il codice», davanti alla
    /// schermata di recupero): il database che non si apre va tolto davvero, non messo da parte.
    /// Prima restava sul telefono, e se un giorno si fosse riaperto sarebbero tornati i giorni
    /// di prima, senza testi (la chiave nel frattempo era cambiata).
    func removeUnopenedStore() {
        guard problem != nil else { return }
        #if DEBUG
        if DebugSettings.simulatesBrokenStore {
            // Rotto per finta: i file veri non si toccano.
            DebugSettings.simulatesBrokenStore = false
            retry()
            return
        }
        #endif
        for url in Self.relatedFiles(of: Self.configuration.url) {
            try? FileManager.default.removeItem(at: url)
        }
        retry()
    }

    /// Sposta il database e i suoi file di supporto in `Da recuperare/<data e ora>/`.
    private static func setAsideStore() {
        let storeURL = configuration.url
        let fileManager = FileManager.default
        let stamp = Date.now.formatted(.iso8601.year().month().day().time(includingFractionalSeconds: false)
            .timeSeparator(.omitted).dateTimeSeparator(.standard))
        let folder = storeURL.deletingLastPathComponent()
            .appendingPathComponent("Da recuperare", isDirectory: true)
            .appendingPathComponent(stamp, isDirectory: true)
        do {
            try fileManager.createDirectory(at: folder, withIntermediateDirectories: true)
            for url in relatedFiles(of: storeURL) where fileManager.fileExists(atPath: url.path) {
                try fileManager.moveItem(at: url, to: folder.appendingPathComponent(url.lastPathComponent))
            }
            logger.info("Database messo da parte in \(folder.lastPathComponent, privacy: .public)")
        } catch {
            logger.error("Non sono riuscito a mettere da parte il database: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// «Cancella tutto»: via anche i dati messi da parte da un vecchio «Ricomincia da capo».
    static func removeSetAsideStores() {
        let folder = configuration.url.deletingLastPathComponent()
            .appendingPathComponent("Da recuperare", isDirectory: true)
        try? FileManager.default.removeItem(at: folder)
    }

    /// Il database, poi `-wal`, poi `-shm`: l'ordine conta per `applyFileProtection`.
    private static func relatedFiles(of storeURL: URL) -> [URL] {
        [storeURL,
         URL(fileURLWithPath: storeURL.path + "-wal"),
         URL(fileURLWithPath: storeURL.path + "-shm")]
    }

    // MARK: - Protezione

    /// Marca il file SQLite e il suo `-wal` (dove stanno le scritture recenti, dati veri) come
    /// `.complete`: illeggibili quando il dispositivo è bloccato, cifrati via Secure Enclave.
    /// Livello 1 della cifratura descritta in specifica (sezione 6); il Livello 2
    /// (campo-per-campo, CryptoKit) è già applicato dai modelli tramite `EncryptedField`.
    ///
    /// Fino al passo 5 il `-wal` non la riceveva mai: il nome era sbagliato (`default.store.wal`).
    /// Il `-shm` resta com'è apposta: non contiene dati, solo un indice, e SQLite lo tiene mappato
    /// in memoria; renderlo illeggibile a telefono bloccato non proteggerebbe niente e potrebbe far
    /// cadere l'app nei secondi in cui passa in background.
    private static func applyFileProtection(container: ModelContainer) {
        guard let storeURL = container.configurations.first?.url else { return }

        for url in relatedFiles(of: storeURL).prefix(2) where FileManager.default.fileExists(atPath: url.path) {
            do {
                try FileManager.default.setAttributes(
                    [.protectionKey: FileProtectionType.complete],
                    ofItemAtPath: url.path
                )
            } catch {
                logger.error("Impossibile impostare la Data Protection su \(url.lastPathComponent, privacy: .public): \(error.localizedDescription, privacy: .public)")
            }
        }
    }
}

#if DEBUG
/// L'errore finto di `-debugBrokenStore YES`.
private struct DebugBrokenStore: Error, CustomStringConvertible {
    var description: String { "database rotto per finta (-debugBrokenStore)" }
}
#endif
