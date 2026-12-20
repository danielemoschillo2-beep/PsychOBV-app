import Foundation
import SwiftData

/// Il primo giorno nell'app, quando non è un giorno qualunque.
///
/// - **Onboarding fatto tardi** (issue #21, #22): da un'ora prima dell'orario della sera scelto
///   non ha senso il check-in del mattino né un obiettivo per oggi. Si sceglie una cosa per
///   domani, oppure si comincia già stasera con la riflessione della sera.
/// - **Il primo giorno è il giorno libero** (issue #16): prima di dare la pausa, si chiede se
///   si vuole cominciare lo stesso.
///
/// I parametri `today` sono facoltativi e, se mancano, valgono il giorno dell'app: si legge
/// dentro le funzioni perché i valori di partenza dei parametri non girano sul main actor.
enum FirstDay {

    /// Chiave del giorno in cui la persona ha già scelto cosa fare dopo l'onboarding tardi.
    static let handledKey = "firstDay.lateHandled"

    // MARK: - Onboarding fatto tardi (#21)

    /// `true` se oggi è il giorno dell'onboarding e l'onboarding è finito quando per l'app era
    /// già sera: da un'ora prima dell'orario della sera scelto (21:30 → dalle 20:30). È la stessa
    /// soglia che apre da sola la riflessione della sera, così «sera» vuol dire una cosa sola.
    ///
    /// Dinamico da settembre 2026 (#22): prima era fisso alle 18. Fino alle 4 di notte è ancora
    /// sera (#33): un onboarding finito all'una è «tardi», e il giorno dopo è quello che comincia
    /// alle 4.
    ///
    /// Con in più un **limite fisso** (`latestStartHour`): con la sera alle 23:30 la soglia
    /// sarebbe le 22:30, e alle 22:15 l'app darebbe ancora un obiettivo per oggi. Vale quello
    /// che arriva prima.
    static func isLateStart(user: User, today: Date? = nil, calendar: Calendar = .current) -> Bool {
        let today = today ?? AppClock.shared.today
        guard AppClock.isDate(user.creationDate, inDay: today, calendar: calendar) else { return false }
        return EveningSchedule.isEvening(now: user.creationDate, user: user, calendar: calendar)
            || calendar.component(.hour, from: user.creationDate) >= latestStartHour
    }

    /// Dopo quest'ora l'onboarding è comunque «tardi», qualunque sia l'orario della sera.
    static let latestStartHour = 21

    /// La scelta della sera è già stata fatta (obiettivo per domani, «decido domani», sera).
    static func lateStartHandled(today: Date? = nil) -> Bool {
        let today = today ?? AppClock.shared.today
        guard let saved = UserDefaults.standard.object(forKey: handledKey) as? Date else { return false }
        return Calendar.current.isDate(saved, inSameDayAs: today)
    }

    static func markLateStartHandled(today: Date? = nil) {
        let today = today ?? AppClock.shared.today
        UserDefaults.standard.set(today, forKey: handledKey)
    }

    /// Domani è il giorno libero: la sera dell'onboarding non si propone l'obiettivo per domani,
    /// ne parliamo domani mattina (#16).
    static func isTomorrowPauseDay(user: User, today: Date? = nil, calendar: Calendar = .current) -> Bool {
        let today = today ?? AppClock.shared.today
        guard let pause = user.pauseWeekday,
              let tomorrow = calendar.date(byAdding: .day, value: 1, to: today) else { return false }
        return calendar.component(.weekday, from: tomorrow) == pause
    }

    /// Salva l'obiettivo scelto stasera per domani.
    @MainActor
    static func planTomorrow(_ text: String, templateID: UUID?, user: User, context: ModelContext,
                             today: Date? = nil) {
        let today = today ?? AppClock.shared.today
        user.plannedGoalText = text
        user.plannedGoalDate = Calendar.current.date(byAdding: .day, value: 1, to: today)
        user.plannedGoalTemplateID = templateID
        try? context.save()
    }

    /// I due esempi per domani (`TomorrowGoalView`): quelli che il motore darebbe domattina al
    /// primo obiettivo, col colore detto nell'onboarding e all'ora del promemoria del mattino.
    @MainActor
    static func tomorrowExamples(user: User, context: ModelContext, today: Date? = nil) -> [MorningEngine.Proposal] {
        let today = today ?? AppClock.shared.today
        guard let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: today) else { return [] }
        let morning = MorningEngine.Today(
            reading: StoryReader.read(""), mood: user.initialMood, valence: user.initialMoodValue,
            moodFromOnboarding: true, date: tomorrow,
            hour: user.reminderMorningHour, minute: user.reminderMorningMinute, seed: user.id.uuidString
        )
        let decision = MorningEngine.decide(morning, memory: MorningMemory.read(user: user, context: context, today: tomorrow))
        return decision.examples.isEmpty ? [decision.goal].compactMap { $0 } : decision.examples
    }

    // MARK: - Il primo giorno è il giorno libero (#16)

    /// `true` se la persona non ha ancora mai avuto una giornata con una risposta (né obiettivo,
    /// né pausa, né giornata piena): è il suo primo giorno vero.
    @MainActor
    static func hasNeverStarted(user: User, context: ModelContext) -> Bool {
        let userID = user.id
        let count = (try? context.fetchCount(FetchDescriptor<DailyGoal>(
            predicate: #Predicate { $0.userID == userID }
        ))) ?? 0
        return count == 0
    }
}
