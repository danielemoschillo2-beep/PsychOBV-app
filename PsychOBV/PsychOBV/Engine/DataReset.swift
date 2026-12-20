import Foundation
import SwiftData
import os

/// «Cancella tutto» (8a): toglie dal telefono tutto quello che la persona ha lasciato nell'app e
/// riporta all'onboarding. È una voce normale delle impostazioni, non nascosta (design, sezione 8).
///
/// Si cancella oggetto per oggetto e non con la cancellazione in blocco: così le schermate che
/// leggono i dati (`@Query`) se ne accorgono subito e si passa all'onboarding senza riaprire.
/// Le frasi vecchie degli obiettivi (`GoalTemplate`, non più usate dalla Fase 9) restano: sono
/// dell'app, non della persona, e non sono cifrate. La chiave di cifratura si cambia, e il blocco
/// dell'app si toglie.
enum DataReset {
    private static let logger = Logger(subsystem: "com.danielemoschillo.PsychOBV", category: "reset")

    /// Le cose «viste una volta sola» e le scelte di una sera: ricominciando, devono ricomparire.
    static let rememberedKeys = [
        "intro.morningSeen",
        "tree.explanationSeen",
        // La spiegazione dell'Orbita, che non c'è più: si toglie anche lei, se è rimasta.
        "orbit.explanationSeen",
        "missedDay.askedFor",
        "evening.skippedDay",
        FirstDay.handledKey,
    ]

    @MainActor
    static func eraseEverything(context: ModelContext) {
        // Se i dati non si aprono, quello che arriva qui è il database vuoto di riserva: si
        // riprova, e se ancora non si apre i file si tolgono dal telefono così come sono.
        var context = context
        let data = DataController.shared
        if data.problem != nil {
            if data.retry() {
                context = data.container.mainContext
            } else {
                data.removeUnopenedStore()
            }
        }
        do {
            try context.fetch(FetchDescriptor<KeywordLog>()).forEach(context.delete)
            try context.fetch(FetchDescriptor<MoodEntry>()).forEach(context.delete)
            try context.fetch(FetchDescriptor<DailyGoal>()).forEach(context.delete)
            try context.fetch(FetchDescriptor<StreakRecord>()).forEach(context.delete)
            try context.fetch(FetchDescriptor<User>()).forEach(context.delete)
            try context.save()
        } catch {
            logger.error("Cancellazione non riuscita: \(error.localizedDescription, privacy: .public)")
        }
        rememberedKeys.forEach(UserDefaults.standard.removeObject(forKey:))
        DataController.removeSetAsideStores()
        DataExport.removeFiles()
        // Una chiave di cifratura nuova: quella vecchia non protegge più niente e non deve
        // restare sul telefono. Il blocco dell'app si toglie con i dati.
        Encryptor.shared.rotateKey()
        AppLock.shared.disable()
        Task { await NotificationManager.cancelAll() }
        #if DEBUG
        // Gli strumenti di test ricostruiscono le schermate quando i dati cambiano.
        DebugSettings.shared.dataDidChange()
        #endif
    }
}
