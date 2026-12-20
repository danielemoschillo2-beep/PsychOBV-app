import Foundation
import SwiftData

/// Dai dati dell'app all'albero (issue #8): quanti giorni fatti in tutto, la serie di adesso coi
/// colori dei mattini, e i giorni di riposo dentro la serie. La forma la decide `TreeGrowth`.
enum TreeStory {
    /// L'albero di una persona, oggi. La prima volta fissa nel profilo la versione delle regole.
    static func tree(user: User, context: ModelContext) -> TreeGrowth.Tree {
        if user.treeVersion == nil {
            user.treeVersion = TreeGrowth.currentVersion
            try? context.save()
        }
        let userID = user.id
        let goals = (try? context.fetch(FetchDescriptor<DailyGoal>(
            predicate: #Predicate { $0.userID == userID },
            sortBy: [SortDescriptor(\.date)]
        ))) ?? []
        // Solo i racconti del mattino: servono i loro colori, non le sere né i pensieri del momento.
        let morningType = MoodEntryType.morningStory.rawValue
        let entries = (try? context.fetch(FetchDescriptor<MoodEntry>(
            predicate: #Predicate { $0.userID == userID && $0.typeRaw == morningType }
        ))) ?? []
        let streak = (try? context.fetch(FetchDescriptor<StreakRecord>(
            predicate: #Predicate { $0.userID == userID }
        )).first?.currentStreak) ?? 0

        // Il colore di ogni mattina, col giorno dell'app (il racconto fatto all'una è di ieri).
        var morning: [Date: MoodColor] = [:]
        for entry in entries where entry.type == .morningStory {
            if let color = entry.color { morning[AppClock.day(of: entry.timestamp)] = color }
        }

        let calendar = Calendar.current
        let days = goals.map { goal -> Day in
            let day = calendar.startOfDay(for: goal.date)
            if goal.isCompleted { return .done(day, morning[day] ?? .nonSaprei) }
            if goal.generationMode == .pause || goal.generationMode == .accommodation { return .rest(day) }
            return .other(day)
        }
        let done = days.filter { if case .done = $0 { return true } else { return false } }.count
        return TreeGrowth.tree(pieces: done, series: series(days, streak: streak),
                               version: user.treeVersion ?? TreeGrowth.currentVersion)
    }

    /// Un giorno con un obiettivo, in ordine di data.
    enum Day {
        case done(Date, MoodColor)
        /// Giorno libero o giornata piena.
        case rest(Date)
        /// Un obiettivo non fatto, o un giorno senza niente da fare per l'albero.
        case other(Date)
    }

    /// La serie di adesso: gli ultimi `streak` giorni fatti, con i giorni di riposo che stanno fra
    /// loro e dopo l'ultimo. Prima del primo giorno fatto della serie non conta niente.
    static func series(_ days: [Day], streak: Int) -> [TreeGrowth.SeriesDay] {
        guard streak > 0 else { return [] }
        var series: [TreeGrowth.SeriesDay] = []
        var doneLeft = streak
        // All'indietro, dall'ultimo giorno, finché non si sono contati tutti i giorni fatti.
        for day in days.reversed() {
            switch day {
            case .done(_, let mood):
                series.append(.done(mood))
                doneLeft -= 1
            case .rest:
                series.append(.rest)
            case .other:
                break
            }
            if doneLeft == 0 { break }
        }
        return series.reversed()
    }
}
