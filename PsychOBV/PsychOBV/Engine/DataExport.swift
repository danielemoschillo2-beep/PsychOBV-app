import Foundation
import SwiftData

/// «Esporta tutto» (8a): i dati della persona in un file di testo che si legge senza programmi
/// speciali. **È un diritto, non una cortesia** (piano, Fase 8).
///
/// Il file si crea sul telefono, in una cartella temporanea, e parte solo se la persona lo
/// manda o lo salva dal menu di condivisione di iOS: l'app non lo invia da nessuna parte.
/// I testi sono in chiaro — è la persona che li porta via, ed è giusto che possa leggerli. Per
/// questo sul telefono il file dura poco: si toglie appena si chiude il menu di condivisione.
enum DataExport {
    nonisolated private static let filePrefix = "PsychOBV - i miei dati"

    @MainActor
    static func makeFile(user: User, context: ModelContext, now: Date? = nil) throws -> URL {
        // L'orologio dell'app si legge qui dentro, non come valore di partenza del parametro:
        // i valori di partenza non girano sul main actor, e `AppClock` sì.
        let now = now ?? AppClock.shared.now
        let text = document(user: user, context: context, now: now)
        let name = "\(filePrefix) \(now.formatted(.iso8601.year().month().day())).txt"
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        try Data(text.utf8).write(to: url, options: [.atomic, .completeFileProtection])
        return url
    }

    /// Toglie dal telefono i file preparati per la condivisione. Si chiama alla chiusura del menu,
    /// all'avvio (se l'app si era chiusa prima) e da «Cancella tutto».
    nonisolated static func removeFiles() {
        let manager = FileManager.default
        let folder = manager.temporaryDirectory
        let names = (try? manager.contentsOfDirectory(atPath: folder.path)) ?? []
        for name in names where name.hasPrefix(filePrefix) {
            try? manager.removeItem(at: folder.appendingPathComponent(name))
        }
    }

    @MainActor
    static func document(user: User, context: ModelContext, now: Date) -> String {
        let italian = Locale(identifier: "it_IT")
        let userID = user.id
        let goals = (try? context.fetch(FetchDescriptor<DailyGoal>(
            predicate: #Predicate { $0.userID == userID }, sortBy: [SortDescriptor(\.date)]
        ))) ?? []
        let entries = (try? context.fetch(FetchDescriptor<MoodEntry>(
            predicate: #Predicate { $0.userID == userID }, sortBy: [SortDescriptor(\.timestamp)]
        ))) ?? []
        let streak = (try? context.fetch(FetchDescriptor<StreakRecord>(
            predicate: #Predicate { $0.userID == userID }
        )))?.first

        func time(_ date: Date) -> String {
            date.formatted(.dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits))
        }
        func clock(_ hour: Int, _ minute: Int) -> String { String(format: "%02d:%02d", hour, minute) }

        var lines: [String] = []
        lines.append("PsychOBV — i tuoi dati")
        lines.append("Esportati \(now.formatted(.dateTime.weekday(.wide).day().month(.wide).year().locale(italian))) alle \(time(now))")
        lines.append("")

        lines.append("PROFILO")
        if let name = user.name { lines.append("Nome: \(name)") }
        lines.append("Cominciato: \(user.creationDate.formatted(.dateTime.day().month(.wide).year().locale(italian)))")
        if let motivation = user.motivation { lines.append("Cosa ti ha portato qui: \(motivation)") }
        if let mood = user.initialMood { lines.append("Umore di partenza: \(mood.eveningTitle)") }
        if let freeTime = user.freeTimeLevel.flatMap(OnboardingFreeTime.init(rawValue:)) {
            lines.append("Tempo libero: \(freeTime.title)")
        }
        if let pause = user.pauseWeekday.flatMap({ Weekday(calendarWeekday: $0) }) {
            lines.append("Giorno di pausa: \(pause.title)")
        }
        lines.append("Promemoria: la mattina alle \(clock(user.reminderMorningHour, user.reminderMorningMinute)), la sera alle \(clock(user.reminderEveningHour, user.reminderEveningMinute))")
        if let name = user.trustedContactName {
            let relation = user.trustedContactRelation.map { " (\($0))" } ?? ""
            let phone = user.trustedContactPhone.map { ", \($0)" } ?? ""
            lines.append("Persona di fiducia: \(name)\(relation)\(phone)")
        }
        if let message = user.presetMessage { lines.append("Messaggio pronto: «\(message)»") }
        lines.append("")

        if let streak {
            lines.append("SERIE")
            lines.append("Giorni di fila adesso: \(streak.currentStreak) · Il più lungo: \(streak.longestStreak)")
            lines.append("")
        }

        // I giorni, dal primo all'ultimo: mattina, pensieri, sera.
        let calendar = Calendar.current
        // Come nell'app, il giorno comincia alle 4: la sera scritta all'una resta nella sua sera.
        let days = Set(goals.map { calendar.startOfDay(for: $0.date) }
                       + entries.map { AppClock.day(of: $0.timestamp, calendar: calendar) }).sorted()
        if !days.isEmpty { lines.append("I GIORNI") }
        for day in days {
            lines.append("")
            lines.append(day.formatted(.dateTime.weekday(.wide).day().month(.wide).year().locale(italian)))
            let dayEntries = entries.filter { AppClock.isDate($0.timestamp, inDay: day, calendar: calendar) }

            for entry in dayEntries where entry.type == .morningStory {
                let mood = entry.color.map { " · \($0.eveningTitle)" } ?? ""
                lines.append("  Mattina\(mood): «\(entry.freeText ?? "")»")
            }
            if let goal = goals.first(where: { calendar.isDate($0.date, inSameDayAs: day) }) {
                switch goal.generationMode {
                case .pause:
                    // I giorni senza obiettivo della Fase 9 si salvano come pausa: la prima
                    // risposta dell'app dice quale.
                    switch goal.outcome {
                    case .pauseProposed: lines.append("  Giorno di pausa, scelto la mattina")
                    case .grave: lines.append("  Un giorno difficile: per oggi niente")
                    case .support: lines.append("  Niente obiettivo: il messaggio di supporto")
                    default: lines.append("  Giorno libero")
                    }
                case .accommodation:
                    lines.append("  Giornata già piena: niente obiettivo")
                default:
                    let done = goal.completionTimestamp.map { " — fatto alle \(time($0))" }
                        ?? (goal.isCompleted ? " — fatto" : "")
                    lines.append("  Obiettivo: \(goal.goalText ?? "")\(done)")
                    // Da dove viene, di che tipo, quanto grande (Fase 9): i giorni di prima non lo sanno.
                    let details = [goal.source?.title, goal.category, goal.size?.title].compactMap { $0 }
                    if !details.isEmpty { lines.append("    " + details.joined(separator: " · ")) }
                    if goal.rerolls > 0 {
                        lines.append("    Chiesto un altro: " + (goal.rerolls == 1 ? "una volta" : "\(goal.rerolls) volte"))
                    }
                    if goal.askedAnyway { lines.append("    Giornata piena, obiettivo chiesto lo stesso") }
                    // Le proposte viste e non tenute (Fase 9): l'app non le ripropone per una settimana.
                    let others = goal.shownTemplateIDs.filter { $0 != goal.templateID }
                        .compactMap { GoalPhrases.shared.phrase(uuid: $0)?.text }
                    if !others.isEmpty { lines.append("    Proposte viste: " + others.map { "«\($0)»" }.joined(separator: " · ")) }
                }
                // Il perché della risposta dell'app: per chi legge i dati, non per giudicare la giornata.
                if !goal.reasons.isEmpty { lines.append("    Perché: " + goal.reasons.joined(separator: "; ")) }
            }
            for entry in dayEntries where entry.type == .moment {
                let words = entry.freeText.map { ": «\($0)»" } ?? ""
                lines.append("  Alle \(time(entry.timestamp)) · \(entry.color?.eveningTitle ?? "")\(words)")
            }
            for entry in dayEntries where entry.type == .eveningReflection {
                let words = entry.freeText.map { ": «\($0)»" } ?? ""
                lines.append("  Sera · \(entry.color?.eveningTitle ?? "")\(words)")
            }
            for entry in dayEntries where entry.type == .shieldReason {
                lines.append("  Giorno saltato: «\(entry.freeText ?? "")»")
            }
        }
        lines.append("")
        return lines.joined(separator: "\n")
    }
}
