import Foundation
import SwiftData

/// Cosa succede quando un giorno finisce (Fase 7).
///
/// All'apertura dell'app si guardano i giorni chiusi e non ancora valutati, fino a ieri:
/// - obiettivo fatto → la serie va avanti;
/// - giorno libero o giornata piena → la serie **resta ferma**, non si rompe;
/// - giorno saltato → si chiede cosa è successo (10b) e, se c'è lo scudo, si può tenere.
///
/// La serie non si azzera da sola prima della domanda: la decisione passa sempre dalla
/// persona («Tienilo» / «Lascia perdere»). Lo scudo è uno a settimana, si ricarica il lunedì,
/// non si accumula e non si attiva mai in automatico.
enum DayRollover {
    /// Le quattro risposte del design: nessuna è quella giusta.
    static let answers = [
        "Non ho avuto un minuto",
        "Non ce la facevo",
        "Mi è passato di mente",
        "Ho fatto altro, e va bene",
    ]

    /// Quello che resta da sistemare prima di cominciare la giornata.
    struct Pending {
        /// I giorni saltati, dal più vecchio al più recente.
        let missedDays: [Date]
        /// Lo scudo si può offrire: ce n'è uno questa settimana **e** il giorno saltato è uno solo.
        let canShield: Bool

        var lastMissedDay: Date { missedDays.last ?? AppClock.shared.today }
    }

    // MARK: - Cosa è rimasto aperto

    static func pending(user: User, context: ModelContext, today: Date = AppClock.shared.today) -> Pending? {
        let calendar = Calendar.current
        guard let record = streakRecord(user: user, context: context) else { return nil }
        refreshWeek(record, today: today, calendar: calendar)

        guard let yesterday = calendar.date(byAdding: .day, value: -1, to: today) else { return nil }
        let userID = user.id
        let goals = (try? context.fetch(FetchDescriptor<DailyGoal>(
            predicate: #Predicate { $0.userID == userID }
        ))) ?? []

        // Si parte dal primo giorno davvero usato: chi ha appena installato l'app non ha
        // saltato niente.
        guard let firstDay = goals.map(\.date).min() else { return nil }
        var day = calendar.startOfDay(for: max(nextDay(after: record.lastEvaluatedDay, calendar: calendar) ?? firstDay, firstDay))

        var missed: [Date] = []
        while day <= yesterday {
            if isMissed(day, goals: goals, user: user, calendar: calendar) {
                missed.append(day)
            }
            guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
            day = next
        }

        guard !missed.isEmpty else {
            // Niente da chiedere: i giorni sono comunque valutati.
            record.lastEvaluatedDay = yesterday
            try? context.save()
            return nil
        }

        return Pending(
            missedDays: missed,
            // Lo scudo copre un giorno, non una settimana: con più giorni saltati non si offre.
            canShield: missed.count == 1 && record.shieldsAvailableThisWeek > 0
        )
    }

    /// Il giorno è saltato se c'era un obiettivo vero rimasto lì, o se l'app non è stata
    /// aperta per niente in un giorno che non era quello libero.
    private static func isMissed(_ day: Date, goals: [DailyGoal], user: User, calendar: Calendar) -> Bool {
        if let goal = goals.first(where: { calendar.isDate($0.date, inSameDayAs: day) }) {
            if goal.isCompleted { return false }
            return !(goal.generationMode == .pause || goal.generationMode == .accommodation)
        }
        if let pauseWeekday = user.pauseWeekday, calendar.component(.weekday, from: day) == pauseWeekday {
            return false
        }
        return true
    }

    // MARK: - La decisione

    /// Chiude la faccenda: salva la risposta, usa lo scudo se è stato scelto, aggiorna la serie.
    /// - Returns: `true` se la serie riparte da uno.
    @discardableResult
    static func resolve(
        _ pending: Pending,
        answer: String?,
        note: String?,
        usesShield: Bool,
        noteIsDictated: Bool = false,
        user: User,
        context: ModelContext,
        today: Date = AppClock.shared.today
    ) -> Bool {
        let calendar = Calendar.current
        if let answer {
            let note = note?.trimmingCharacters(in: .whitespacesAndNewlines)
            context.insert(MoodEntry(
                userID: user.id,
                timestamp: AppClock.shared.now,
                // Stesso tipo dello scudo: è questa risposta che lo attiva.
                type: .shieldReason,
                freeText: (note?.isEmpty ?? true) ? answer : "\(answer) — \(note!)",
                // Come la sera: dettata solo se la riga c'è davvero (#32).
                isDictated: noteIsDictated && !(note?.isEmpty ?? true)
            ))
        }

        let record = streakRecord(user: user, context: context)
        var streakBroken = true
        if usesShield, pending.canShield, let record {
            record.shieldsAvailableThisWeek = max(record.shieldsAvailableThisWeek - 1, 0)
            record.shieldedDay = pending.lastMissedDay
            streakBroken = false
        } else {
            record?.currentStreak = 0
        }
        if let record, let yesterday = calendar.date(byAdding: .day, value: -1, to: today) {
            record.lastEvaluatedDay = yesterday
        }
        try? context.save()
        return streakBroken
    }

    /// Il record di sempre: dopo lo slancio perso resta dov'è, e la scena lo dice.
    static func longestStreak(user: User, context: ModelContext) -> Int {
        streakRecord(user: user, context: context)?.longestStreak ?? 0
    }

    // MARK: - Scudi della settimana

    /// Uno a settimana, si ricarica il lunedì. Non si accumula: resta uno.
    private static func refreshWeek(_ record: StreakRecord, today: Date, calendar: Calendar) {
        var weekCalendar = calendar
        weekCalendar.firstWeekday = 2
        guard let thisWeek = weekCalendar.dateInterval(of: .weekOfYear, for: today)?.start else { return }
        guard record.weekStartDate < thisWeek else { return }
        record.weekStartDate = thisWeek
        record.shieldsAvailableThisWeek = shieldsPerWeek
    }

    static let shieldsPerWeek = 1

    // MARK: - Aiutini

    private static func streakRecord(user: User, context: ModelContext) -> StreakRecord? {
        let userID = user.id
        return try? context.fetch(FetchDescriptor<StreakRecord>(
            predicate: #Predicate { $0.userID == userID }
        )).first
    }

    private static func nextDay(after day: Date?, calendar: Calendar) -> Date? {
        guard let day else { return nil }
        return calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: day))
    }
}
