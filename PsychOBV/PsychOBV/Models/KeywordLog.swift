import Foundation
import SwiftData

/// Il nome di sempre: punta alla versione del database che usa l'app (`Persistence/AppSchema.swift`).
typealias KeywordLog = SchemaV2.KeywordLog

extension SchemaV2 {
    /// Una parola chiave estratta da un `MoodEntry` (specifica sezione 4). `category` (es. "lavoro",
    /// "sonno", "ansia") è solo un'etichetta di dizionario, non sensibile. `extractedWord` invece è
    /// un frammento del linguaggio reale dell'utente e va cifrato come qualunque altro testo libero.
    @Model
    final class KeywordLog {
        @Attribute(.unique) var id: UUID
        var moodEntryID: UUID
        var category: String
        var timestamp: Date

        private var extractedWordCiphertext: Data?

        init(
            id: UUID = UUID(),
            moodEntryID: UUID,
            category: String,
            extractedWord: String,
            timestamp: Date
        ) {
            self.id = id
            self.moodEntryID = moodEntryID
            self.category = category
            self.timestamp = timestamp
            self.extractedWordCiphertext = EncryptedField.encrypt(extractedWord)
        }

        var extractedWord: String? {
            get { EncryptedField.decrypt(extractedWordCiphertext) }
            set { extractedWordCiphertext = EncryptedField.encrypt(newValue) }
        }
    }
}
