import Foundation
import SwiftData

/// Il nome di sempre: punta alla versione del database che usa l'app (`Persistence/AppSchema.swift`).
typealias StreakRecord = SchemaV2.StreakRecord

extension SchemaV2 {
    /// Contatore di giorni consecutivi. Nessun campo qui è testo libero: nessuna cifratura
    /// campo-per-campo necessaria, resta protetto solo dal Data Protection del database.
    @Model
    final class StreakRecord {
        @Attribute(.unique) var userID: UUID
        var currentStreak: Int
        var longestStreak: Int
        var longestStreakMonth: Date?     // primo giorno del mese in cui è avvenuto il record (5a: "a giugno")
        var lastCompletedDay: Date?
        var shieldsAvailableThisWeek: Int // uno a settimana, si ricarica il lunedì (10b)
        var weekStartDate: Date           // per sapere quando ricaricare gli scudi
        /// L'ultimo giorno già valutato dal passaggio di giornata (Fase 7): evita di richiedere
        /// due volte conto dello stesso giorno.
        var lastEvaluatedDay: Date?
        /// Il giorno tenuto con lo scudo, se c'è stato.
        var shieldedDay: Date?

        init(
            userID: UUID,
            currentStreak: Int = 0,
            longestStreak: Int = 0,
            longestStreakMonth: Date? = nil,
            lastCompletedDay: Date? = nil,
            shieldsAvailableThisWeek: Int = 1,
            weekStartDate: Date,
            lastEvaluatedDay: Date? = nil,
            shieldedDay: Date? = nil
        ) {
            self.userID = userID
            self.currentStreak = currentStreak
            self.longestStreak = longestStreak
            self.longestStreakMonth = longestStreakMonth
            self.lastCompletedDay = lastCompletedDay
            self.shieldsAvailableThisWeek = shieldsAvailableThisWeek
            self.weekStartDate = weekStartDate
            self.lastEvaluatedDay = lastEvaluatedDay
            self.shieldedDay = shieldedDay
        }
    }
}
