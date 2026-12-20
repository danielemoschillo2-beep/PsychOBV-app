import Foundation
import SwiftData

/// La memoria letta dai dati dell'app: racconti e umore del mattino, colore e parole della sera,
/// obiettivi, scudo, profilo dell'onboarding. I testi si decifrano solo per le ultime due
/// settimane, restano in memoria per il tempo della lettura e non escono dal telefono.
extension MorningMemory {
    static func read(user: User, context: ModelContext, today: Date? = nil) -> MemoryReading {
        let calendar = Calendar.current
        let today = today ?? AppClock.shared.today
        return read(days: days(user: user, context: context, today: today, calendar: calendar),
                    profile: profile(of: user), today: today, calendar: calendar)
    }

    static func profile(of user: User) -> Profile {
        Profile(creationDate: user.creationDate,
                motivation: OnboardingMotivation.saved(user.motivation),
                freeTime: user.freeTimeLevel.flatMap { OnboardingFreeTime(rawValue: $0) },
                pauseWeekday: user.pauseWeekday)
    }

    /// Tutti i giorni dal primo usato fino a ieri, anche quelli senza risposta.
    static func days(user: User, context: ModelContext, today: Date, calendar: Calendar) -> [Day] {
        let userID = user.id
        let entries = (try? context.fetch(FetchDescriptor<MoodEntry>(predicate: #Predicate { $0.userID == userID }))) ?? []
        let goals = (try? context.fetch(FetchDescriptor<DailyGoal>(predicate: #Predicate { $0.userID == userID }))) ?? []
        let record = (try? context.fetch(FetchDescriptor<StreakRecord>(predicate: #Predicate { $0.userID == userID })))?.first
        let today = calendar.startOfDay(for: today)
        let windowStart = calendar.date(byAdding: .day, value: -windowDays, to: today) ?? today

        var byDay: [Date: Day] = [:]
        for entry in entries.sorted(by: { $0.timestamp < $1.timestamp }) {
            let date = AppClock.day(of: entry.timestamp, calendar: calendar)
            guard date < today else { continue }
            var day = byDay[date] ?? Day(date: date)
            switch entry.type {
            case .morningStory where !day.hasMorningStory:
                day.hasMorningStory = true
                day.morningColor = entry.color
                day.morningValence = entry.valence
                if date >= windowStart { day.story = entry.freeText }
            case .eveningReflection:
                day.eveningColor = entry.color ?? day.eveningColor
                if date >= windowStart, let words = entry.freeText, !words.isEmpty { day.eveningWords = words }
            default:
                break
            }
            // La pagina di supporto della sera, di un pensiero o della riga del giorno saltato non
            // lascia un segno a parte: si riconosce rileggendo il testo salvato, con lo stesso
            // controllo che l'ha fatta aprire (versione 1.0, decisione 2).
            if date >= windowStart, !day.supportShown, SafetyCheck.needsSupport(entry.freeText) {
                day.supportShown = true
            }
            byDay[date] = day
        }
        for goal in goals {
            let date = calendar.startOfDay(for: goal.date)
            guard date < today else { continue }
            var day = byDay[date] ?? Day(date: date)
            day.goal = Day.Goal(mode: goal.generationMode, source: goal.source, outcome: goal.outcomeRaw,
                                completed: goal.isCompleted, rerolls: goal.rerolls, askedAnyway: goal.askedAnyway,
                                templateID: goal.templateID, category: goal.category, size: goal.size,
                                shown: goal.shownTemplateIDs)
            // Il supporto del mattino (anche dopo la riga del giorno saltato) è la risposta del giorno.
            if goal.outcomeRaw == CheckInOutcome.support.rawValue { day.supportShown = true }
            byDay[date] = day
        }

        guard let first = byDay.keys.min() else { return [] }
        var result: [Day] = []
        var date = first
        while date < today {
            var day = byDay[date] ?? Day(date: date)
            day.isPauseDay = user.pauseWeekday == calendar.component(.weekday, from: date)
            if let shielded = record?.shieldedDay, calendar.isDate(shielded, inSameDayAs: date) { day.shielded = true }
            result.append(day)
            guard let next = calendar.date(byAdding: .day, value: 1, to: date) else { break }
            date = next
        }
        return result
    }
}
