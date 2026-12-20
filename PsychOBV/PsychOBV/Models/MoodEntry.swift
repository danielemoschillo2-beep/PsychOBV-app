import Foundation
import SwiftData

/// Il nome di sempre: punta alla versione del database che usa l'app (`Persistence/AppSchema.swift`).
typealias MoodEntry = SchemaV2.MoodEntry

extension SchemaV2 {
    /// Una risposta registrata dall'utente: racconto del mattino (scritto o dettato), riflessione della sera,
    /// motivo dello scudo, o eventuale check-in "dopo" (specifica 2.6, non ancora in UI).
    /// `freeText` è sempre cifrato campo-per-campo: è il contenuto più sensibile dell'intera app.
    @Model
    final class MoodEntry {
        @Attribute(.unique) var id: UUID
        var userID: UUID
        var timestamp: Date
        var typeRaw: String
        var colorRaw: Int?      // MoodColor.rawValue — nil per motivo_scudo, che non ha colore associato
        var intensity: Int?     // 1...5, opzionale (specifica 7); non esposto nel design attuale

        // Non sensibili. `questionID` solo al mattino; `isDictated` in ogni testo scritto di sé
        // (mattino, sera, pensieri, «Cosa è successo?»).
        var questionID: String?     // quale domanda è stata posta (le domande ruotano, vedi `MorningQuestion`)
        var isDictated: Bool = false // il testo viene (anche) da dettatura: i refusi non sono un racconto vago

        private var freeTextCiphertext: Data?
        /// Posizione del cursore «Come ti senti?» (0...1), cifrata: è una misura dell'umore.
        private var valenceCiphertext: Data?

        init(
            id: UUID = UUID(),
            userID: UUID,
            timestamp: Date,
            type: MoodEntryType,
            color: MoodColor? = nil,
            intensity: Int? = nil,
            freeText: String? = nil,
            questionID: String? = nil,
            isDictated: Bool = false,
            valence: Double? = nil
        ) {
            self.id = id
            self.userID = userID
            self.timestamp = timestamp
            self.typeRaw = type.rawValue
            self.colorRaw = color?.rawValue
            self.intensity = intensity
            self.freeTextCiphertext = EncryptedField.encrypt(freeText)
            self.questionID = questionID
            self.isDictated = isDictated
            self.valenceCiphertext = EncryptedField.encrypt(valence.map { String($0) })
        }

        var type: MoodEntryType {
            get { MoodEntryType(rawValue: typeRaw) ?? .morningStory }
            set { typeRaw = newValue.rawValue }
        }

        var color: MoodColor? {
            get { colorRaw.flatMap(MoodColor.init(rawValue:)) }
            set { colorRaw = newValue?.rawValue }
        }

        /// 0 = molto pesante, 1 = molto bene. `nil` se il cursore è stato saltato.
        var valence: Double? {
            get { EncryptedField.decrypt(valenceCiphertext).flatMap(Double.init) }
            set { valenceCiphertext = EncryptedField.encrypt(newValue.map { String($0) }) }
        }

        var freeText: String? {
            get { EncryptedField.decrypt(freeTextCiphertext) }
            set { freeTextCiphertext = EncryptedField.encrypt(newValue) }
        }
    }
}
