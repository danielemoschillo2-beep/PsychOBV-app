import Foundation
import SwiftData

/// Il nome di sempre: punta alla versione del database che usa l'app (`Persistence/AppSchema.swift`).
typealias GoalTemplate = SchemaV2.GoalTemplate

extension SchemaV2 {
    /// Le frasi-obiettivo di prima del motore (43, scelte a caso). **Non più usate** dalla Fase 9,
    /// passo 8: le frasi stanno in `Resources/GoalPhrases.json` (`GoalPhrases`). Il modello resta
    /// nello schema perché i database già creati lo contengono, e gli obiettivi vecchi ne portano
    /// ancora l'identificativo in `DailyGoal.templateID`.
    /// Contenuto dell'app, non dati personali dell'utente: nessuna cifratura.
    @Model
    final class GoalTemplate {
        @Attribute(.unique) var id: UUID
        var text: String
        var category: String
        var targetIntensity: Int          // scala arbitraria, da tarare in Fase 5
        var profileType: String?          // es. profilo motivazionale a cui si adatta meglio
        /// Tempo libero minimo, sulla scala di onboarding 2b: 0 quasi niente, 1 qualche ritaglio,
        /// 2 un'ora buona, 3 tempo ne ho. Lo userà il criterio di scelta in Fase 9.
        var minFreeTimeLevel: Int?
        var minutes: Int?                 // durata indicativa
        var validatedByProfessional: Bool

        init(
            id: UUID = UUID(),
            text: String,
            category: String,
            targetIntensity: Int,
            profileType: String? = nil,
            minFreeTimeLevel: Int? = nil,
            minutes: Int? = nil,
            validatedByProfessional: Bool = false
        ) {
            self.id = id
            self.text = text
            self.category = category
            self.targetIntensity = targetIntensity
            self.profileType = profileType
            self.minFreeTimeLevel = minFreeTimeLevel
            self.minutes = minutes
            self.validatedByProfessional = validatedByProfessional
        }
    }
}
