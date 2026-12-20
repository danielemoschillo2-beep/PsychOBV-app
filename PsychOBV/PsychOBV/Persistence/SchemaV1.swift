import Foundation
import SwiftData

/// **La versione 1 del database, ferma** (4 novembre 2026 – 14 novembre 2026).
///
/// È la fotografia dei telefoni che hanno ancora i dati di prima del nome (passo 6). Serve solo a
/// SwiftData, per sapere da dove parte un telefono e portarlo alla versione 2: l'app non la usa
/// mai direttamente, usa i modelli di `Models/`.
///
/// **Non si tocca più.** Ci sono solo i campi salvati, con gli stessi nomi, tipi e valori di
/// partenza di allora: le proprietà calcolate (testi decifrati, enum) non fanno parte della forma
/// del database e qui non servono. Cambiare anche un nome vorrebbe dire che un telefono con la
/// versione 1 non si riconosce più, e vedrebbe la schermata di recupero.
enum SchemaV1: VersionedSchema {
    static let versionIdentifier = Schema.Version(1, 0, 0)

    static var models: [any PersistentModel.Type] {
        [User.self, MoodEntry.self, DailyGoal.self, StreakRecord.self, KeywordLog.self, GoalTemplate.self]
    }

    @Model
    final class User {
        @Attribute(.unique) var id: UUID
        var creationDate: Date
        var authMethodRaw: String
        var motivation: String?
        var freeTimeLevel: Int?
        var initialMoodRaw: Int?
        var initialMoodValue: Double?
        var pauseWeekday: Int?
        var reminderMorningHour: Int
        var reminderMorningMinute: Int
        var reminderEveningHour: Int
        var reminderEveningMinute: Int
        var reminderDayEnabled: Bool = true
        var reminderDayHour: Int = 16
        var reminderDayMinute: Int = 0
        private var trustedContactNameCiphertext: Data?
        private var trustedContactRelationCiphertext: Data?
        private var trustedContactPhoneCiphertext: Data?
        private var presetMessageCiphertext: Data?
        private var plannedGoalCiphertext: Data?
        var plannedGoalDate: Date?
        var plannedGoalTemplateID: UUID?
        var treeVersion: Int?

        init(id: UUID, creationDate: Date, authMethodRaw: String) {
            self.id = id
            self.creationDate = creationDate
            self.authMethodRaw = authMethodRaw
            self.reminderMorningHour = 7
            self.reminderMorningMinute = 30
            self.reminderEveningHour = 21
            self.reminderEveningMinute = 30
        }
    }

    @Model
    final class MoodEntry {
        @Attribute(.unique) var id: UUID
        var userID: UUID
        var timestamp: Date
        var typeRaw: String
        var colorRaw: Int?
        var intensity: Int?
        var questionID: String?
        var isDictated: Bool = false
        private var freeTextCiphertext: Data?
        private var valenceCiphertext: Data?

        init(id: UUID, userID: UUID, timestamp: Date, typeRaw: String) {
            self.id = id
            self.userID = userID
            self.timestamp = timestamp
            self.typeRaw = typeRaw
        }
    }

    @Model
    final class DailyGoal {
        @Attribute(.unique) var id: UUID
        var userID: UUID
        var date: Date
        var category: String?
        var generationModeRaw: String
        var isCompleted: Bool
        var completionTimestamp: Date?
        var templateID: UUID?
        var sizeRaw: String?
        var sourceRaw: String?
        var outcomeRaw: String?
        var rerolls: Int = 0
        var askedAnyway: Bool = false
        var shownTemplateIDsRaw: String?
        var checkInTime: Date?
        private var goalTextCiphertext: Data?
        private var reasonsCiphertext: Data?

        init(id: UUID, userID: UUID, date: Date, generationModeRaw: String) {
            self.id = id
            self.userID = userID
            self.date = date
            self.generationModeRaw = generationModeRaw
            self.isCompleted = false
        }
    }

    @Model
    final class KeywordLog {
        @Attribute(.unique) var id: UUID
        var moodEntryID: UUID
        var category: String
        var timestamp: Date
        private var extractedWordCiphertext: Data?

        init(id: UUID, moodEntryID: UUID, category: String, timestamp: Date) {
            self.id = id
            self.moodEntryID = moodEntryID
            self.category = category
            self.timestamp = timestamp
        }
    }

    @Model
    final class GoalTemplate {
        @Attribute(.unique) var id: UUID
        var text: String
        var category: String
        var targetIntensity: Int
        var profileType: String?
        var minFreeTimeLevel: Int?
        var minutes: Int?
        var validatedByProfessional: Bool

        init(id: UUID, text: String, category: String, targetIntensity: Int) {
            self.id = id
            self.text = text
            self.category = category
            self.targetIntensity = targetIntensity
            self.validatedByProfessional = false
        }
    }

    @Model
    final class StreakRecord {
        @Attribute(.unique) var userID: UUID
        var currentStreak: Int
        var longestStreak: Int
        var longestStreakMonth: Date?
        var lastCompletedDay: Date?
        var shieldsAvailableThisWeek: Int
        var weekStartDate: Date
        var lastEvaluatedDay: Date?
        var shieldedDay: Date?

        init(userID: UUID, weekStartDate: Date) {
            self.userID = userID
            self.currentStreak = 0
            self.longestStreak = 0
            self.shieldsAvailableThisWeek = 1
            self.weekStartDate = weekStartDate
        }
    }
}
