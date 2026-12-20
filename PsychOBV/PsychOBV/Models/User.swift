import Foundation
import SwiftData

/// Il nome di sempre: punta alla versione del database che usa l'app (`Persistence/AppSchema.swift`).
typealias User = SchemaV2.User

extension SchemaV2 {
    /// Profilo utente, costruito dall'onboarding (2a–2f).
    /// `trustedContact*` e `presetMessage` sono cifrati campo-per-campo: sono dati personali
    /// su una terza persona e un testo libero, non solo protetti dal Data Protection del file.
    @Model
    final class User {
        @Attribute(.unique) var id: UUID
        var creationDate: Date
        var authMethodRaw: String

        // Onboarding — non sensibili in senso stretto (scelte tra opzioni fisse), niente cifratura campo-per-campo
        var motivation: String?          // 2a
        var freeTimeLevel: Int?          // 2b — slider, scala arbitraria da definire in UI
        var initialMoodRaw: Int?         // 2c — MoodColor.rawValue
        /// 2c — posizione del cursore (0…1), `nil` con «Piena, troppo». Serve al primo check-in
        /// del mattino, che nel giorno dell'onboarding non richiede l'umore (issue #11).
        var initialMoodValue: Double?
        var pauseWeekday: Int?           // 2d — 1 (domenica) ... 7 (sabato), Calendar.current convention

        // Solo ora/minuti (0-23 / 0-59). DateComponents non è persistibile da SwiftData
        // (contiene un riferimento a Calendar che il motore di introspezione rifiuta).
        var reminderMorningHour: Int
        var reminderMorningMinute: Int
        var reminderEveningHour: Int
        var reminderEveningMinute: Int
        /// Il promemoria dell'obiettivo durante il giorno (issue #37): acceso di partenza. L'ora vale
        /// per gli obiettivi senza momento e per quelli scritti dalla persona (vedi `GoalReminder`).
        var reminderDayEnabled: Bool = true
        var reminderDayHour: Int = 16
        var reminderDayMinute: Int = 0

        // Cifrati — persona di fiducia (2e) e messaggio predefinito (2f)
        private var trustedContactNameCiphertext: Data?
        private var trustedContactRelationCiphertext: Data?
        /// Il numero, se scelto dai contatti (Parliamone, 7c): «Manda» apre Messaggi già indirizzato.
        private var trustedContactPhoneCiphertext: Data?
        private var presetMessageCiphertext: Data?

        // L'obiettivo scelto la sera prima per il giorno dopo (onboarding fatto tardi, issue #21).
        // Non è ancora un `DailyGoal`: se lo fosse, la mattina dopo l'app salterebbe il check-in.
        // Diventa l'obiettivo del giorno solo quando la persona lo tiene, dopo il check-in.
        private var plannedGoalCiphertext: Data?
        /// Il giorno per cui vale. Passato quel giorno, non si propone più.
        var plannedGoalDate: Date?
        /// Se è una frase dell'app (e non scritta a mano), da quale modello viene.
        var plannedGoalTemplateID: UUID?
        /// Con quale versione delle regole è nato il suo albero (issue #8, `TreeGrowth`). Si fissa la
        /// prima volta che l'albero si disegna: se le regole cambiano in un aggiornamento, il suo albero
        /// resta com'era. Vuoto finché l'albero non si è mai visto.
        var treeVersion: Int?

        /// Come la persona vuole essere chiamata (passo 6, versione 2 del database). Cifrato come
        /// la persona di fiducia. Vuoto se ha scelto «Preferisco di no».
        private var nameCiphertext: Data?

        init(
            id: UUID = UUID(),
            creationDate: Date,
            authMethod: AuthMethod = .local,
            reminderMorningHour: Int = 7,
            reminderMorningMinute: Int = 30,
            reminderEveningHour: Int = 21,
            reminderEveningMinute: Int = 30
        ) {
            self.id = id
            self.creationDate = creationDate
            self.authMethodRaw = authMethod.rawValue
            self.reminderMorningHour = reminderMorningHour
            self.reminderMorningMinute = reminderMorningMinute
            self.reminderEveningHour = reminderEveningHour
            self.reminderEveningMinute = reminderEveningMinute
        }

        var authMethod: AuthMethod {
            get { AuthMethod(rawValue: authMethodRaw) ?? .local }
            set { authMethodRaw = newValue.rawValue }
        }

        var initialMood: MoodColor? {
            get { initialMoodRaw.flatMap(MoodColor.init(rawValue:)) }
            set { initialMoodRaw = newValue?.rawValue }
        }

        /// Il nome per i saluti, già pulito: `nil` se non c'è o è fatto solo di spazi.
        var name: String? {
            get {
                let clean = EncryptedField.decrypt(nameCiphertext)?.trimmingCharacters(in: .whitespacesAndNewlines)
                return clean?.isEmpty == false ? clean : nil
            }
            set {
                let clean = newValue?.trimmingCharacters(in: .whitespacesAndNewlines)
                nameCiphertext = clean?.isEmpty == false ? EncryptedField.encrypt(clean) : nil
            }
        }

        /// `nil` se l'utente ha saltato 2e ("Non ho nessuno da mettere").
        var trustedContactName: String? {
            get { EncryptedField.decrypt(trustedContactNameCiphertext) }
            set { trustedContactNameCiphertext = EncryptedField.encrypt(newValue) }
        }

        var trustedContactRelation: String? {
            get { EncryptedField.decrypt(trustedContactRelationCiphertext) }
            set { trustedContactRelationCiphertext = EncryptedField.encrypt(newValue) }
        }

        var trustedContactPhone: String? {
            get { EncryptedField.decrypt(trustedContactPhoneCiphertext) }
            set { trustedContactPhoneCiphertext = EncryptedField.encrypt(newValue) }
        }

        var presetMessage: String? {
            get { EncryptedField.decrypt(presetMessageCiphertext) }
            set { presetMessageCiphertext = EncryptedField.encrypt(newValue) }
        }

        var plannedGoalText: String? {
            get { EncryptedField.decrypt(plannedGoalCiphertext) }
            set { plannedGoalCiphertext = EncryptedField.encrypt(newValue) }
        }

        /// L'obiettivo scelto ieri sera per oggi, se c'è e se vale proprio per `day`.
        func plannedGoal(for day: Date) -> (text: String, templateID: UUID?)? {
            guard let date = plannedGoalDate, Calendar.current.isDate(date, inSameDayAs: day),
                  let text = plannedGoalText, !text.isEmpty else { return nil }
            return (text, plannedGoalTemplateID)
        }

        func clearPlannedGoal() {
            plannedGoalText = nil
            plannedGoalDate = nil
            plannedGoalTemplateID = nil
        }
    }
}
