import Foundation
import SwiftData

/// Il nome di sempre: punta alla versione del database che usa l'app (`Persistence/AppSchema.swift`).
typealias DailyGoal = SchemaV2.DailyGoal

extension SchemaV2 {
    /// L'obiettivo di un giorno specifico. `goalText` è cifrato: anche quando viene da una frase
    /// dell'app (non sensibile in sé) il testo può essere riscritto/personalizzato dall'utente (3d,
    /// cold start), quindi il campo va sempre trattato come sensibile.
    @Model
    final class DailyGoal {
        @Attribute(.unique) var id: UUID
        var userID: UUID
        var date: Date              // giorno di calendario, non timestamp preciso
        var category: String?       // il tipo della frase («cura», «persone»…); prima della Fase 9 «energia», «connessione»… — non sensibile
        var generationModeRaw: String
        var isCompleted: Bool
        var completionTimestamp: Date?
        var templateID: UUID?       // la frase dell'app (`GoalPhrases`), se l'obiettivo viene da lì; prima della Fase 9, un `GoalTemplate`

        // Fase 9, passo 1: quello che serve al motore per imparare. Nell'app non si vede;
        // si legge nell'esportazione e, più avanti, nel pannello di test.
        var sizeRaw: String?            // `GoalSize`, dalla frase; vuoto se scritto a mano
        var sourceRaw: String?          // `GoalSource`; vuoto per pausa e giornata piena
        var outcomeRaw: String?         // la prima risposta dell'app (`CheckInOutcome`), prima delle scelte della persona
        var rerolls: Int = 0            // quante volte «Dammene un altro» (o «Ne scelgo un altro»)
        var askedAnyway: Bool = false   // 10c: «Dammi comunque un obiettivo»
        /// Le frasi mostrate stamattina, anche quelle non tenute (cambiate con «Dammene un altro»,
        /// esempi della 3d non scelti): per una settimana non tornano (algoritmo.md, sezione 13).
        /// Solo riferimenti alle frasi dell'app, separati da virgole.
        var shownTemplateIDsRaw: String?
        /// Quando è stato scelto, con l'orologio dell'app: il promemoria del giorno non arriva prima
        /// di due ore da qui (issue #37). Vuoto per i giorni salvati prima.
        var checkInTime: Date?

        private var goalTextCiphertext: Data?
        /// Il perché della scelta, cifrato: parla del racconto («nomina un esame»).
        private var reasonsCiphertext: Data?

        init(
            id: UUID = UUID(),
            userID: UUID,
            date: Date,
            goalText: String?,
            category: String? = nil,
            generationMode: GoalGenerationMode,
            templateID: UUID? = nil
        ) {
            self.id = id
            self.userID = userID
            self.date = date
            self.category = category
            self.generationModeRaw = generationMode.rawValue
            self.isCompleted = false
            self.completionTimestamp = nil
            self.templateID = templateID
            self.goalTextCiphertext = EncryptedField.encrypt(goalText)
        }

        var generationMode: GoalGenerationMode {
            get { GoalGenerationMode(rawValue: generationModeRaw) ?? .userWritten }
            set { generationModeRaw = newValue.rawValue }
        }

        var size: GoalSize? {
            get { sizeRaw.flatMap(GoalSize.init(rawValue:)) }
            set { sizeRaw = newValue?.rawValue }
        }

        var source: GoalSource? {
            get { sourceRaw.flatMap(GoalSource.init(rawValue:)) }
            set { sourceRaw = newValue?.rawValue }
        }

        var shownTemplateIDs: [UUID] {
            get { shownTemplateIDsRaw?.split(separator: ",").compactMap { UUID(uuidString: String($0)) } ?? [] }
            set { shownTemplateIDsRaw = newValue.isEmpty ? nil : newValue.map(\.uuidString).joined(separator: ",") }
        }

        var outcome: CheckInOutcome? {
            get { outcomeRaw.flatMap(CheckInOutcome.init(rawValue:)) }
            set { outcomeRaw = newValue?.rawValue }
        }

        /// Frasi brevi, una per riga. Vuoto per i giorni salvati prima della Fase 9.
        var reasons: [String] {
            get {
                EncryptedField.decrypt(reasonsCiphertext)?
                    .components(separatedBy: "\n")
                    .filter { !$0.isEmpty } ?? []
            }
            set { reasonsCiphertext = newValue.isEmpty ? nil : EncryptedField.encrypt(newValue.joined(separator: "\n")) }
        }

        /// `nil` quando `generationMode` è `.pause` o `.accommodation` (nessun obiettivo quel giorno).
        var goalText: String? {
            get { EncryptedField.decrypt(goalTextCiphertext) }
            set { goalTextCiphertext = EncryptedField.encrypt(newValue) }
        }

        func markCompleted(at date: Date) {
            isCompleted = true
            completionTimestamp = date
        }
    }
}
