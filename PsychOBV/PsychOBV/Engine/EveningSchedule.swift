import Foundation
import SwiftData

/// Quando l'app propone la riflessione della sera (4b → 4a → 4c).
///
/// Regole:
/// - si apre da sola solo **di sera**: da un'ora prima dell'orario scelto per il promemoria
///   serale fino alle 4 di notte, quando comincia il giorno dopo (issue #33: chi va a letto
///   all'una la ritrova ancora);
/// - una volta per sera: se è già stata fatta, o se la persona ha detto «Stasera lascio
///   stare», fino a domani non ricompare;
/// - non chiede mai dell'obiettivo del mattino (design, sezione 4).
enum EveningSchedule {
    /// Quanto prima del promemoria la sera è già «sera». Chi va a dormire presto non deve
    /// aspettare le 21:30 per poterla fare.
    static let leadTime: TimeInterval = 60 * 60

    static func isEvening(now: Date, user: User, calendar: Calendar = .current) -> Bool {
        // Dopo mezzanotte e prima delle 4 è ancora la sera di ieri.
        if calendar.component(.hour, from: now) < AppClock.dayStartHour { return true }
        guard let reminder = calendar.date(
            bySettingHour: user.reminderEveningHour, minute: user.reminderEveningMinute, second: 0, of: now
        ) else { return false }
        return now >= reminder.addingTimeInterval(-leadTime)
    }

    /// `true` se oggi c'è già una riflessione della sera salvata.
    static func isDone(today: Date, user: User, context: ModelContext) -> Bool {
        let userID = user.id
        let type = MoodEntryType.eveningReflection.rawValue
        // La sera di un giorno arriva fino alle 4 del giorno dopo.
        let start = AppClock.start(of: today)
        let end = AppClock.end(of: today)
        let count = (try? context.fetchCount(FetchDescriptor<MoodEntry>(predicate: #Predicate {
            $0.userID == userID && $0.typeRaw == type && $0.timestamp >= start && $0.timestamp < end
        }))) ?? 0
        return count > 0
    }

    // MARK: - «Stasera lascio stare» senza colore

    private static let skippedKey = "evening.skippedDay"

    /// Nessun dato salvato: si ricorda solo che stasera non va riproposta.
    static func markSkipped(today: Date) {
        UserDefaults.standard.set(dayNumber(today), forKey: skippedKey)
    }

    static func wasSkipped(today: Date) -> Bool {
        UserDefaults.standard.object(forKey: skippedKey) as? Int == dayNumber(today)
    }

    private static func dayNumber(_ date: Date) -> Int {
        Int(Calendar.current.startOfDay(for: date).timeIntervalSinceReferenceDate / 86_400)
    }
}
