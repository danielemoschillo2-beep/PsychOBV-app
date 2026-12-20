import Foundation
import SwiftData
import Observation

/// Pannelli a livello di schermo della Home (design system, "State management"):
/// non sono annidati nella colonna dell'obiettivo, coprono tutto lo schermo.
enum HomePanel {
    case none
    case done       // 10a — obiettivo completato
    case confirm    // 7d  — conferma prima di aprire Parliamone
    case talk       // 7a–7c — Parliamone: la pagina, il respiro, il messaggio
}

@Observable
@MainActor
final class HomeViewModel {
    private(set) var goalText: String?
    private(set) var morningStory: String?
    private(set) var morningMood: MoodColor?
    /// Posizione del cursore di stamattina (0…1), `nil` se saltato: serve solo a caricare
    /// un po' di più il colore dello sfondo verso gli estremi.
    private(set) var morningValence: Double?
    private(set) var previousEveningMood: MoodColor?
    /// L'umore di **stasera**, appena fatto il check-in della sera: da lì fino alle 4 la Home ha il
    /// colore della sera, non più quello del mattino (Daniele, 4 novembre 2026, prima prova).
    private(set) var tonightMood: MoodColor?
    /// Posizione del cursore di stasera (0…1), `nil` se saltato.
    private(set) var tonightValence: Double?
    /// L'ultimo pensiero del momento di oggi (issue #14): si **somma** alle macchie del mattino.
    private(set) var latestMoment: MomentTint?
    private(set) var streak: Int = 0
    private(set) var isGoalCompleted = false
    /// `true` quando l'app rinuncia a dare un obiettivo (giornata piena) o è giorno di pausa.
    private(set) var hasGoal = true
    /// Perché oggi non c'è un obiettivo: `.accommodation` (giornata piena) o `.pause`. `nil` negli altri casi.
    private(set) var noGoalReason: GoalGenerationMode?
    /// La prima risposta dell'app di stamattina (`DailyGoal.outcomeRaw`): distingue i giorni senza
    /// obiettivo nuovi della Fase 9, pausa presa, fatto grave, supporto, dal giorno libero.
    private(set) var todayOutcome: CheckInOutcome?
    /// La sera dell'onboarding fatto tardi (#21): oggi niente obiettivo, si comincia domani.
    private(set) var startsTomorrow = false
    /// L'obiettivo scelto stasera per domani, se c'è.
    private(set) var tomorrowGoal: String?
    /// La settimana in corso (Home e festa di «Fatto»).
    private(set) var week: WeekStrip = .empty
    /// L'albero della festa, preso appena si fa «Fatto», con la foglia di oggi.
    private(set) var celebrationTree: TreeGrowth.Tree?

    var panel: HomePanel = .none

    /// Dopo un pensiero salvato: rilegge solo i colori, il resto non è cambiato.
    func reloadMoods() {
        guard let user else { return }
        loadMoodEntries(userID: user.id, today: AppClock.shared.today, calendar: .current)
    }

    private var context: ModelContext?
    private var user: User?
    private var todayGoal: DailyGoal?
    private var streakRecord: StreakRecord?

    func load(context: ModelContext, user: User) {
        self.context = context
        self.user = user

        let calendar = Calendar.current
        let today = AppClock.shared.today
        let userID = user.id

        // Obiettivo di oggi
        let goalDescriptor = FetchDescriptor<DailyGoal>(
            predicate: #Predicate { $0.userID == userID && $0.date == today }
        )
        todayGoal = try? context.fetch(goalDescriptor).first

        // Serie
        let streakDescriptor = FetchDescriptor<StreakRecord>(
            predicate: #Predicate { $0.userID == userID }
        )
        streakRecord = try? context.fetch(streakDescriptor).first

        seedPlaceholderDayIfNeeded(userID: userID, today: today)
        loadMoodEntries(userID: userID, today: today, calendar: calendar)
        refresh()
    }

    /// Crea la serie alla prima apertura. L'obiettivo e il racconto **non** si seminano più:
    /// arrivano dal check-in del mattino (Fase 4).
    private func seedPlaceholderDayIfNeeded(userID: UUID, today: Date) {
        guard let context, streakRecord == nil else { return }

        let record = StreakRecord(userID: userID, weekStartDate: AppClock.shared.today)
        context.insert(record)
        streakRecord = record
        try? context.save()
    }

    private func loadMoodEntries(userID: UUID, today: Date, calendar: Calendar) {
        guard let context else { return }

        let descriptor = FetchDescriptor<MoodEntry>(
            predicate: #Predicate { $0.userID == userID },
            sortBy: [SortDescriptor(\.timestamp, order: .reverse)]
        )
        let entries = (try? context.fetch(descriptor)) ?? []

        // Racconto del mattino di oggi. «Oggi» è il giorno dell'app, che comincia alle 4 (#33).
        let todayMorning = entries.first {
            $0.type == .morningStory && AppClock.isDate($0.timestamp, inDay: today, calendar: calendar)
        }
        morningStory = todayMorning?.freeText
        morningValence = todayMorning?.valence
        // Prima del check-in la Home non ha colore in alto: la giornata non è ancora stata
        // aperta. Se il check-in c'è stato ma il cursore è stato saltato, resta il beige
        // «non saprei» — la giornata è aperta, il colore no.
        morningMood = todayMorning.map { $0.color ?? .nonSaprei }
        // La sera dell'onboarding fatto tardi non c'è un mattino: il colore è quello appena
        // scelto nell'onboarding (#21).
        if todayMorning == nil, let user, FirstDay.isLateStart(user: user, today: today) {
            morningMood = user.initialMood
            morningValence = user.initialMoodValue
        }

        // La sera di oggi, se c'è già stata. Anche quella fatta dopo mezzanotte: fino alle 4 è
        // ancora oggi. Senza colore (cursore saltato) resta il beige «non saprei», come al mattino.
        let tonight = entries.first {
            $0.type == .eveningReflection && AppClock.isDate($0.timestamp, inDay: today, calendar: calendar)
        }
        tonightMood = tonight.map { $0.color ?? .nonSaprei }
        tonightValence = tonight?.valence

        // L'ultimo pensiero di oggi: conta solo quello, sennò lo sfondo si riempie. Dopo la sera
        // conta solo un pensiero scritto dopo: quelli di prima li ha già coperti la sera.
        let after = tonight?.timestamp
        latestMoment = entries.first { entry in
            entry.type == .moment && AppClock.isDate(entry.timestamp, inDay: today, calendar: calendar)
                && entry.timestamp > (after ?? .distantPast)
        }.flatMap { entry in
            entry.color.map { MomentTint(mood: $0, valence: entry.valence, id: entry.id.uuidString) }
        }

        // Umore della sera: **solo quella di ieri**. Se ieri sera non c'è stato check-in,
        // niente velatura: un colore vecchio di settimane non deve restare sullo schermo.
        let yesterday = calendar.date(byAdding: .day, value: -1, to: today)
        previousEveningMood = entries.first { entry in
            guard entry.type == .eveningReflection, let yesterday else { return false }
            // Anche quella scritta dopo mezzanotte: fino alle 4 era ancora ieri sera.
            return AppClock.isDate(entry.timestamp, inDay: yesterday, calendar: calendar)
        }?.color
    }

    private func refresh() {
        goalText = todayGoal?.goalText
        todayOutcome = todayGoal?.outcome
        isGoalCompleted = todayGoal?.isCompleted ?? false
        streak = streakRecord?.currentStreak ?? 0

        let mode = todayGoal?.generationMode
        let today = AppClock.shared.today
        startsTomorrow = todayGoal == nil && (user.map { FirstDay.isLateStart(user: $0, today: today) } ?? false)
        tomorrowGoal = startsTomorrow
            ? Calendar.current.date(byAdding: .day, value: 1, to: today).flatMap { user?.plannedGoal(for: $0)?.text }
            : nil
        hasGoal = !startsTomorrow && !(mode == .pause || mode == .accommodation)
        noGoalReason = hasGoal || startsTomorrow ? nil : mode
        week = currentWeek()
    }

    /// I 7 giorni della settimana in corso, da lunedì. Dati già salvati, niente di nuovo:
    /// obiettivo fatto → il colore di quel mattino («né su né giù» se il cursore era stato
    /// saltato); pausa o giornata piena → la serie passa; il giorno tenuto con lo scudo → passa
    /// anche lui; il resto → niente.
    private func currentWeek() -> WeekStrip {
        guard let context, let user else { return .empty }
        var calendar = Calendar(identifier: .gregorian)
        calendar.firstWeekday = 2
        let today = AppClock.shared.today
        guard let weekStart = calendar.dateInterval(of: .weekOfYear, for: today)?.start,
              let weekEnd = calendar.date(byAdding: .day, value: 7, to: weekStart) else { return .empty }
        let userID = user.id

        let goals = (try? context.fetch(FetchDescriptor<DailyGoal>(
            predicate: #Predicate { $0.userID == userID && $0.date >= weekStart && $0.date < weekEnd }
        ))) ?? []
        let from = AppClock.start(of: weekStart, calendar: calendar)
        let to = AppClock.start(of: weekEnd, calendar: calendar)
        let mornings = (try? context.fetch(FetchDescriptor<MoodEntry>(
            predicate: #Predicate { $0.userID == userID && $0.timestamp >= from && $0.timestamp < to }
        )))?.filter { $0.type == .morningStory } ?? []

        let shielded = streakRecord?.shieldedDay
        let days: [WeekStrip.Day] = (0..<7).map { offset in
            guard let day = calendar.date(byAdding: .day, value: offset, to: weekStart) else { return .none }
            // Lo scudo tiene un giorno saltato: c'è o no un obiettivo, la serie passa.
            let isShielded = shielded.map { calendar.isDate($0, inSameDayAs: day) } ?? false
            guard let goal = goals.first(where: { calendar.isDate($0.date, inSameDayAs: day) }) else {
                return isShielded ? .shielded : .none
            }
            switch goal.generationMode {
            case .pause, .accommodation:
                return .rest
            default:
                guard goal.isCompleted else { return isShielded ? .shielded : .none }
                let color = mornings.first { AppClock.isDate($0.timestamp, inDay: day, calendar: calendar) }?.color
                return .done(color ?? .nonSaprei)
            }
        }
        let todayIndex = calendar.dateComponents([.day], from: weekStart, to: today).day ?? 0
        return WeekStrip(days: days, todayIndex: min(max(todayIndex, 0), 6))
    }

    /// "Fatto": segna l'obiettivo, incrementa la serie, apre la schermata piena 10a.
    func markDone() {
        guard let context, let todayGoal, !todayGoal.isCompleted else {
            prepareCelebration()
            panel = .done
            return
        }

        todayGoal.markCompleted(at: AppClock.shared.now)

        if let streakRecord {
            streakRecord.currentStreak += 1
            streakRecord.lastCompletedDay = AppClock.shared.today
            if streakRecord.currentStreak > streakRecord.longestStreak {
                streakRecord.longestStreak = streakRecord.currentStreak
                // Il mese del giorno dell'app: un «Fatto» all'una del primo del mese è del mese prima.
                streakRecord.longestStreakMonth = Calendar.current.dateInterval(of: .month, for: AppClock.shared.today)?.start
            }
        }

        try? context.save()
        // Fatto: il promemoria di oggi non serve più.
        if let user { NotificationManager.refreshGoalReminder(for: user, context: context) }
        refresh()
        prepareCelebration()
        panel = .done
    }

    /// L'albero di adesso per la festa: l'ultima foglia della serie è quella di oggi.
    private func prepareCelebration() {
        guard let context, let user else { return }
        celebrationTree = TreeStory.tree(user: user, context: context)
    }
}

/// Il colore di un pensiero del momento, come lo usa lo sfondo della Home.
struct MomentTint: Equatable {
    let mood: MoodColor
    let valence: Double?
    /// Entra nel seme: ogni pensiero ha le sue macchie, ma riaprendo l'app restano quelle.
    let id: String
}
