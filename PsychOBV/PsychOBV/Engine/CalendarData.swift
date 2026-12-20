import Foundation
import SwiftData

/// I giorni per il calendario (5a), già pronti da disegnare.
///
/// Due cose che non sono ovvie e vengono dal design:
/// - **la serie non è una casella per giorno**: è un nastro continuo che scorre sotto i
///   cerchi e si spezza solo dove la serie si è spezzata davvero;
/// - **i giorni liberi non spezzano il nastro**: restano vuoti e la serie ci passa sopra.
///   È questo che permette di tenere la serie senza sentirsi in debito.
struct CalendarDay: Identifiable {
    let date: Date
    var id: Date { date }
    let isToday: Bool
    let isFuture: Bool
    /// Prima che l'app venisse usata: tenue come il futuro, senza nessun segno di «mancato».
    let isBeforeStart: Bool
    /// Il colore del giorno: quello della sera se c'è, altrimenti quello del mattino.
    let mood: MoodColor?
    /// `false` quando il colore arriva dal mattino: si mostra più tenue.
    let moodFromEvening: Bool
    /// Giorno senza obiettivo per scelta (giorno libero o giornata piena): cerchio vuoto.
    let isRest: Bool
    /// C'è qualcosa da leggere: il giorno si può toccare (5b).
    let hasSomething: Bool
}

struct CalendarMonth: Identifiable {
    let start: Date
    var id: Date { start }
    let title: String
    /// Righe da sette caselle, lunedì per primo. `nil` dove il mese non è ancora cominciato.
    let weeks: [[CalendarDay?]]
    /// «Il più lungo finora, 19 giorni» — sul mese in cui è successo, non come numero a parte.
    let longestNote: String?
}

enum CalendarData {

    static func months(user: User, context: ModelContext, today: Date = AppClock.shared.today) -> [CalendarMonth] {
        var calendar = Calendar(identifier: .gregorian)
        calendar.firstWeekday = 2   // lunedì
        let userID = user.id

        let goals = (try? context.fetch(FetchDescriptor<DailyGoal>(
            predicate: #Predicate { $0.userID == userID }
        ))) ?? []
        let entries = (try? context.fetch(FetchDescriptor<MoodEntry>(
            predicate: #Predicate { $0.userID == userID }
        ))) ?? []
        // Il primo giorno vissuto: il primo obiettivo, o la registrazione se viene prima.
        // Senza nessuno storico il calendario c'è lo stesso (settembre 2026): si mostra
        // l'anno intero, con i giorni tutti tenui.
        let firstGoal = goals.map({ calendar.startOfDay(for: $0.date) }).min()
        let firstDay = min(firstGoal ?? today, AppClock.day(of: user.creationDate, calendar: calendar), today)

        let goalByDay = Dictionary(goals.map { (calendar.startOfDay(for: $0.date), $0) }) { a, _ in a }
        var morning: [Date: MoodColor] = [:]
        var evening: [Date: MoodColor] = [:]
        // I pensieri del momento non colorano il giorno: rendono solo il giorno leggibile (5b).
        var hasMoment: Set<Date> = []
        for entry in entries {
            // Il giorno dell'app, non quello del calendario: la sera fatta all'una è di ieri.
            let day = AppClock.day(of: entry.timestamp, calendar: calendar)
            if entry.type == .moment { hasMoment.insert(day) }
            guard let color = entry.color else { continue }
            if entry.type == .morningStory { morning[day] = color }
            if entry.type == .eveningReflection { evening[day] = color }
        }

        let shieldedDay = (try? context.fetch(FetchDescriptor<StreakRecord>(
            predicate: #Predicate { $0.userID == userID }
        )).first)?.shieldedDay.map { calendar.startOfDay(for: $0) }

        // MARK: Le serie, per «Il più lungo finora»
        //
        // Si scorre la fila dei giorni dal primo all'oggi: un tratto continua finché il giorno
        // «tiene» (fatto, giorno libero, giornata piena, o coperto dallo scudo). Un tratto fatto
        // di soli giorni liberi non è una serie. (Il nastro bianco che le disegnava sotto i giorni
        // non c'è più: la serie si legge sull'albero.)
        var holds: [Date: Bool] = [:]
        var day = firstDay
        while day <= today {
            let goal = goalByDay[day]
            let done = goal?.isCompleted == true
            let rest = goal?.generationMode == .pause || goal?.generationMode == .accommodation
            holds[day] = done || rest || day == shieldedDay
            day = calendar.date(byAdding: .day, value: 1, to: day) ?? today.addingTimeInterval(86_400)
        }

        var runs: [[Date]] = []
        var current: [Date] = []
        day = firstDay
        while day <= today {
            if holds[day] == true {
                current.append(day)
            } else if !current.isEmpty {
                runs.append(current)
                current = []
            }
            day = calendar.date(byAdding: .day, value: 1, to: day) ?? today.addingTimeInterval(86_400)
        }
        if !current.isEmpty { runs.append(current) }
        // Solo i tratti che contengono almeno un giorno davvero fatto.
        runs = runs.filter { $0.contains { goalByDay[$0]?.isCompleted == true } }

        // Il tratto più lungo, contato nei giorni davvero fatti.
        let longest = runs.max { lhs, rhs in
            lhs.filter { goalByDay[$0]?.isCompleted == true }.count
                < rhs.filter { goalByDay[$0]?.isCompleted == true }.count
        }
        let longestCount = longest?.filter { goalByDay[$0]?.isCompleted == true }.count ?? 0
        let longestMonth = longest?.last.map { calendar.dateInterval(of: .month, for: $0)?.start }

        // MARK: I mesi: l'anno in corso, da gennaio a dicembre
        //
        // Per ora solo l'anno in corso, anche se lo storico comincia prima (scelta di
        // settembre 2026). Si costruiscono da dicembre all'indietro e si restituiscono in
        // ordine di calendario: il passato sopra, il futuro sotto.

        var months: [CalendarMonth] = []
        guard let firstMonth = calendar.dateInterval(of: .year, for: today)?.start,
              var monthStart = calendar.date(byAdding: .month, value: 11, to: firstMonth) else { return [] }

        while monthStart >= firstMonth {
            let note = (longestCount > 1 && longestMonth == monthStart)
                ? "Il più lungo finora, \(longestCount) giorni"
                : nil
            months.append(CalendarMonth(
                start: monthStart,
                title: title(for: monthStart, today: today, calendar: calendar),
                weeks: weeks(of: monthStart, calendar: calendar, today: today) { date in
                    CalendarDay(
                        date: date,
                        isToday: calendar.isDate(date, inSameDayAs: today),
                        isFuture: date > today,
                        isBeforeStart: date < firstDay,
                        mood: evening[date] ?? morning[date],
                        moodFromEvening: evening[date] != nil,
                        isRest: goalByDay[date]?.generationMode == .pause
                            || goalByDay[date]?.generationMode == .accommodation,
                        hasSomething: goalByDay[date] != nil || morning[date] != nil || evening[date] != nil
                            || hasMoment.contains(date)
                    )
                },
                longestNote: note
            ))
            guard let previous = calendar.date(byAdding: .month, value: -1, to: monthStart) else { break }
            monthStart = previous
        }
        return months.reversed()
    }

    /// Un giorno solo, come nel calendario: serve ad aprire la sua scheda (5b) anche da fuori,
    /// dalla riga «STAMATTINA» della Home.
    static func day(_ date: Date, user: User, context: ModelContext) -> CalendarDay? {
        months(user: user, context: context)
            .flatMap { $0.weeks.joined().compactMap { $0 } }
            .first { Calendar.current.isDate($0.date, inSameDayAs: date) }
    }

    // MARK: - Griglia

    private static func weeks(
        of monthStart: Date, calendar: Calendar, today: Date,
        make: (Date) -> CalendarDay
    ) -> [[CalendarDay?]] {
        guard let range = calendar.range(of: .day, in: .month, for: monthStart) else { return [] }
        // Lunedì = colonna 0.
        let leading = (calendar.component(.weekday, from: monthStart) + 5) % 7

        var cells: [CalendarDay?] = Array(repeating: nil, count: leading)
        for offset in 0..<range.count {
            guard let date = calendar.date(byAdding: .day, value: offset, to: monthStart) else { continue }
            cells.append(make(date))
        }
        while cells.count % 7 != 0 { cells.append(nil) }
        return stride(from: 0, to: cells.count, by: 7).map { Array(cells[$0..<$0 + 7]) }
    }

    private static func title(for monthStart: Date, today: Date, calendar: Calendar) -> String {
        let sameYear = calendar.component(.year, from: monthStart) == calendar.component(.year, from: today)
        let style = Date.FormatStyle.dateTime.month(.wide).locale(Locale(identifier: "it_IT"))
        let name = monthStart.formatted(sameYear ? style : style.year())
        return name.prefix(1).uppercased() + name.dropFirst()
    }
}
