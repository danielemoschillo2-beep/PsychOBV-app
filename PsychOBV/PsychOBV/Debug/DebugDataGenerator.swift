#if DEBUG
import Foundation
import SwiftData
import os

/// Crea, azzera e ritocca i dati per provare l'app. Scrive attraverso gli stessi modelli
/// dell'app vera: i testi finti passano dalla cifratura come quelli reali.
@MainActor
enum DebugDataGenerator {
    private static let logger = Logger(subsystem: "com.danielemoschillo.PsychOBV", category: "debug")

    /// Seme fisso per persona: stesso profilo + stessi giorni = stesso storico.
    private static func seed(for persona: DebugPersona, days: Int) -> UInt64 {
        let base = UInt64(DebugPersona.allCases.firstIndex(of: persona) ?? 0) + 1
        return base &* 1_000_003 &+ UInt64(days)
    }

    // MARK: - Azzera

    /// Cancella tutti i dati della persona. Le frasi-obiettivo restano: sono contenuto dell'app.
    static func wipeAll(context: ModelContext) {
        do {
            try context.delete(model: KeywordLog.self)
            try context.delete(model: MoodEntry.self)
            try context.delete(model: DailyGoal.self)
            try context.delete(model: StreakRecord.self)
            try context.delete(model: User.self)
            try context.save()
        } catch {
            logger.error("Azzeramento fallito: \(error.localizedDescription, privacy: .public)")
        }
        // Anche le cose che si vedono «una volta sola»: altrimenti, azzerando i dati,
        // la spiegazione del primo giorno e quella dell'albero non ricomparirebbero mai.
        // Anche il blocco dell'app: dopo un azzeramento si riparte senza codice.
        AppLock.shared.disable()
        // Le stesse di «Cancella tutto» nelle impostazioni: un elenco solo, così non si perde niente.
        for key in DataReset.rememberedKeys {
            UserDefaults.standard.removeObject(forKey: key)
        }
        DebugSettings.shared.dataDidChange()
    }

    /// Toglie obiettivo e testi di oggi (data percepita): l'app ripropone il check-in del mattino.
    static func clearToday(context: ModelContext) {
        let today = AppClock.shared.today
        guard let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: today) else { return }

        let goals = (try? context.fetch(FetchDescriptor<DailyGoal>(
            predicate: #Predicate { $0.date == today }
        ))) ?? []
        let entries = (try? context.fetch(FetchDescriptor<MoodEntry>(
            predicate: #Predicate { $0.timestamp >= today && $0.timestamp < tomorrow }
        ))) ?? []

        goals.forEach(context.delete)
        entries.forEach(context.delete)
        try? context.save()
        DebugSettings.shared.dataDidChange()
    }

    // MARK: - Genera

    /// Sostituisce tutti i dati con `days` giorni di storico della persona scelta.
    /// Lo storico finisce **ieri** (data percepita): oggi resta da fare, così si apre il check-in.
    static func generate(persona: DebugPersona, days requestedDays: Int, context: ModelContext) {
        wipeAll(context: context)
        fill(persona: persona, days: requestedDays, context: context)
        DebugSettings.shared.dataDidChange()
    }

    /// Lo storico della persona, aggiunto a `context` senza cancellare niente e senza toccare le
    /// impostazioni: serve anche al banco del check-in, su un database in memoria.
    @discardableResult
    static func fill(persona: DebugPersona, days requestedDays: Int, context: ModelContext) -> User? {
        let calendar = Calendar.current
        let today = AppClock.shared.today
        let days = persona == .nuova ? 0 : max(0, requestedDays)
        var rng = SeededRandom(seed: seed(for: persona, days: days))

        guard let firstDay = calendar.date(byAdding: .day, value: -days, to: today) else { return nil }

        // Onboarding fatto la sera prima del primo giorno.
        let onboardingDate = calendar.date(byAdding: .hour, value: -4, to: firstDay) ?? firstDay
        let user = User(creationDate: onboardingDate, authMethod: .local)
        user.motivation = "Voglio essere più costante"
        user.freeTimeLevel = persona.freeTimeLevel
        user.initialMood = persona.initialMood
        user.pauseWeekday = persona.pauseWeekday
        user.trustedContactName = "Giulia"
        user.trustedContactRelation = "amica"
        user.name = "Sara"
        user.presetMessage = PresetMessage.suggested(to: "Giulia", from: "Sara")
        context.insert(user)

        // Le frasi del motore (Fase 9), come nell'app vera. Una frase data non torna per una
        // settimana, come fa il motore: lo storico finto somiglia a quello vero.
        let phrases = GoalPhrases.shared.phrases
        var lastGiven: [String: Int] = [:]

        var streak = 0
        var longest = 0
        var longestMonth: Date?
        var lastCompleted: Date?
        var shieldWeeks: Set<Date> = []
        var previousSkipped = false
        var hasAnyGoal = false

        for index in 0..<days {
            guard let day = calendar.date(byAdding: .day, value: index, to: firstDay) else { continue }
            let weekday = calendar.component(.weekday, from: day)
            let weekStart = calendar.dateInterval(of: .weekOfYear, for: day)?.start ?? day

            var sim = persona.simulate(
                index: index, total: days,
                isPauseWeekday: weekday == persona.pauseWeekday,
                previousSkipped: previousSkipped,
                rng: &rng
            )
            // Il primissimo obiettivo lo scrive sempre la persona (come fa il motore).
            if sim.checkedIn, !hasAnyGoal, sim.mode == .direct { sim.mode = .userWritten }

            let morningTime = at(day, hour: 7 + Int.random(in: 0...2, using: &rng), minute: Int.random(in: 0...59, using: &rng))
            let eveningTime = at(day, hour: 21, minute: Int.random(in: 0...59, using: &rng))

            if !sim.checkedIn && sim.mode != .pause {
                // Giorno saltato: nessun obiettivo. Lo scudo si usa il giorno dopo,
                // solo scrivendo cosa è successo, e al massimo uno a settimana.
                previousSkipped = true
                if sim.usedShield, !shieldWeeks.contains(weekStart) {
                    shieldWeeks.insert(weekStart)
                    let nextMorning = calendar.date(byAdding: .day, value: 1, to: morningTime) ?? morningTime
                    context.insert(MoodEntry(
                        userID: user.id, timestamp: nextMorning, type: .shieldReason,
                        freeText: DebugPersona.shieldReasons.randomElement(using: &rng)
                    ))
                } else {
                    streak = 0
                }
                continue
            }
            previousSkipped = false

            if sim.checkedIn {
                // Il colore qui è quello che l'analisi darà in Fase 9/10; a volte il testo è dettato.
                context.insert(MoodEntry(
                    userID: user.id, timestamp: morningTime, type: .morningStory,
                    color: sim.morningColor,
                    freeText: DebugPersona.morningStory(for: sim.morningColor, mode: sim.mode, rng: &rng),
                    questionID: MorningQuestion.forDay(day).id,
                    isDictated: rng.chance(0.15),
                    valence: Self.valence(for: sim.morningColor, rng: &rng)
                ))
            }

            let goal: DailyGoal
            switch sim.mode {
            case .direct, .choice:
                let fresh = phrases.filter { phrase in lastGiven[phrase.id].map { index - $0 > MorningMemory.noRepeatDays } ?? true }
                let phrase = (fresh.isEmpty ? phrases : fresh).randomElement(using: &rng)
                if let phrase { lastGiven[phrase.id] = index }
                goal = DailyGoal(userID: user.id, date: day, goalText: phrase?.text,
                                 category: phrase?.type, generationMode: .direct,
                                 templateID: phrase?.uuid)
                goal.size = phrase?.size
                goal.source = .appPhrase
                goal.outcome = .appWritesGoal
                goal.shownTemplateIDs = [phrase?.uuid].compactMap { $0 }
            case .userWritten:
                goal = DailyGoal(userID: user.id, date: day,
                                 goalText: DebugPersona.userWrittenGoals.randomElement(using: &rng),
                                 generationMode: .userWritten)
                goal.source = .typed
                goal.outcome = .userWritesGoal
            case .accommodation, .pause:
                goal = DailyGoal(userID: user.id, date: day, goalText: nil, generationMode: sim.mode)
                goal.outcome = sim.mode == .pause ? .pauseDay : .fullDay
            }
            context.insert(goal)
            // Come il motore: giornate piene e pause non consumano il cold start.
            if sim.mode != .accommodation && sim.mode != .pause { hasAnyGoal = true }

            // Serie provvisoria (le regole definitive sono della Fase 7):
            // fatto = +1; giornata piena e pausa = non si muove; obiettivo non fatto = si azzera.
            switch sim.mode {
            case .pause, .accommodation:
                break
            default:
                if sim.completed {
                    let doneAt = at(day, hour: 12 + Int.random(in: 0...7, using: &rng), minute: Int.random(in: 0...59, using: &rng))
                    goal.markCompleted(at: doneAt)
                    streak += 1
                    lastCompleted = day
                    if streak > longest {
                        longest = streak
                        longestMonth = calendar.dateInterval(of: .month, for: day)?.start
                    }
                } else {
                    streak = 0
                }
            }

            if let evening = sim.eveningColor {
                context.insert(MoodEntry(
                    userID: user.id, timestamp: eveningTime, type: .eveningReflection,
                    color: evening,
                    freeText: DebugPersona.eveningReflection(for: evening, rng: &rng)
                ))
            }
        }

        let currentWeek = calendar.dateInterval(of: .weekOfYear, for: today)?.start ?? today
        // I giorni fino all'altro ieri li ha già contati il generatore (serie e scudi): all'apertura
        // l'app chiede conto solo di ieri, come farebbe con una persona vera. Senza, chiedeva di
        // ogni obiettivo non fatto del mese.
        let dayBeforeYesterday = calendar.date(byAdding: .day, value: -2, to: today)
        context.insert(StreakRecord(
            userID: user.id,
            currentStreak: streak,
            longestStreak: longest,
            longestStreakMonth: longestMonth,
            lastCompletedDay: lastCompleted,
            shieldsAvailableThisWeek: shieldWeeks.contains(currentWeek) ? 0 : 1,
            weekStartDate: currentWeek,
            lastEvaluatedDay: days >= 2 ? dayBeforeYesterday : nil
        ))

        do {
            try context.save()
        } catch {
            logger.error("Generazione fallita: \(error.localizedDescription, privacy: .public)")
        }
        return user
    }

    /// Posizione del cursore coerente con il colore simulato. «Piena» non sta sul cursore:
    /// per quei giorni il cursore risulta saltato.
    private static func valence(for color: MoodColor, rng: inout SeededRandom) -> Double? {
        switch color {
        case .pesante: Double.random(in: 0.05...0.38, using: &rng)
        case .nonSaprei: Double.random(in: 0.42...0.58, using: &rng)
        case .leggero: Double.random(in: 0.62...0.95, using: &rng)
        case .pieno: nil
        }
    }

    private static func at(_ day: Date, hour: Int, minute: Int) -> Date {
        Calendar.current.date(bySettingHour: hour, minute: minute, second: 0, of: day) ?? day
    }
}
#endif
