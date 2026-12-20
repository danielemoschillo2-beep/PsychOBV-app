#if DEBUG
import Foundation

/// Il banco di prova del promemoria dell'obiettivo (issue #37): per ogni mattina, a che ora
/// deve arrivare, o che oggi non arriva; e quali obiettivi lo hanno. Le regole stanno in
/// `GoalReminder`. In fondo, le notifiche in coda su questo telefono.
enum GoalReminderBench {
    struct Case {
        let id: String
        let title: String
        let moment: GoalPhrases.Moment?
        /// Ora del check-in, «HH:MM», il 14 ottobre 2026.
        let checkIn: String
        var day = GoalReminder.defaultMinutes
        var evening = 21 * 60 + 30
        /// «HH:MM», oppure `nil` se oggi non arriva.
        let expected: String?
    }

    static let cases: [Case] = [
        Case(id: "P1", title: "mattina, check-in presto", moment: .morning, checkIn: "07:40", expected: "10:30"),
        Case(id: "P2", title: "mattina, check-in alle 9: due ore dopo", moment: .morning, checkIn: "09:00", expected: "11:00"),
        Case(id: "P3", title: "mattina, check-in alle 10:30: dopo mezzogiorno, niente", moment: .morning, checkIn: "10:30", expected: nil),
        Case(id: "P4", title: "giorno, check-in presto", moment: .daylight, checkIn: "08:00", expected: "15:00"),
        Case(id: "P5", title: "giorno, check-in alle 14: due ore dopo", moment: .daylight, checkIn: "14:00", expected: "16:00"),
        Case(id: "P6", title: "sera, check-in presto", moment: .evening, checkIn: "08:00", expected: "18:30"),
        Case(id: "P7", title: "sera, con la sera alle 18: un'ora prima", moment: .evening, checkIn: "08:00",
             evening: 18 * 60, expected: "17:00"),
        Case(id: "P8", title: "sera, check-in alle 19: troppo vicino alla sera, niente", moment: .evening, checkIn: "19:00", expected: nil),
        Case(id: "P9", title: "senza momento: all'ora della riga", moment: .any, checkIn: "08:00", expected: "16:00"),
        Case(id: "P10", title: "scritto dalla persona, riga alle 13", moment: nil, checkIn: "08:00", day: 13 * 60, expected: "13:00"),
        Case(id: "P11", title: "senza momento, check-in alle 15: due ore dopo", moment: .any, checkIn: "15:00", expected: "17:00"),
        Case(id: "P12", title: "check-in alle 19:30: niente", moment: .any, checkIn: "19:30", expected: nil),
        Case(id: "P13", title: "check-in all'una di notte: è ancora ieri, niente", moment: .any, checkIn: "01:00", expected: nil),
        Case(id: "P14", title: "sera alle 18, riga alle 16", moment: nil, checkIn: "08:00", evening: 18 * 60, expected: "16:00"),
        Case(id: "P15", title: "sera alle 18, riga alle 17:30: troppo vicino, niente", moment: nil, checkIn: "08:00",
             day: 17 * 60 + 30, evening: 18 * 60, expected: nil),
    ]

    /// Quali obiettivi hanno il promemoria.
    struct GoalCase {
        let id: String
        let title: String
        let make: () -> DailyGoal
        let expected: Bool
    }

    static let goalCases: [GoalCase] = {
        func goal(_ text: String?, _ mode: GoalGenerationMode, _ outcome: CheckInOutcome?, done: Bool = false) -> () -> DailyGoal {
            {
                let g = DailyGoal(userID: UUID(), date: .now, goalText: text, generationMode: mode)
                g.outcome = outcome
                if done { g.markCompleted(at: .now) }
                return g
            }
        }
        return [
            GoalCase(id: "O1", title: "3c, frase dell'app", make: goal("Bevi un bicchiere d'acqua.", .direct, .appWritesGoal), expected: true),
            GoalCase(id: "O2", title: "3d, scritto dalla persona", make: goal("Chiamo la nonna.", .userWritten, .userWritesGoal), expected: true),
            GoalCase(id: "O3", title: "già fatto", make: goal("Bevi un bicchiere d'acqua.", .direct, .appWritesGoal, done: true), expected: false),
            GoalCase(id: "O4", title: "giorno libero", make: goal(nil, .pause, .pauseDay), expected: false),
            GoalCase(id: "O5", title: "giornata piena", make: goal(nil, .accommodation, .fullDay), expected: false),
            GoalCase(id: "O6", title: "giornata piena, «Dammi comunque un obiettivo»", make: goal("Bevi un bicchiere d'acqua.", .direct, .fullDay), expected: false),
            GoalCase(id: "O7", title: "«Oggi c'è già»", make: goal("L'esame. Basta quello.", .direct, .commitment), expected: false),
            GoalCase(id: "O8", title: "fatto grave, poi un obiettivo", make: goal("Respira un momento.", .direct, .grave), expected: false),
            GoalCase(id: "O9", title: "pausa proposta, poi un obiettivo", make: goal("Bevi un bicchiere d'acqua.", .direct, .pauseProposed), expected: true),
            GoalCase(id: "O10", title: "obiettivo vuoto", make: goal("   ", .userWritten, .userWritesGoal), expected: false),
        ]
    }()

    private static func date(_ hhmm: String) -> Date {
        let parts = hhmm.split(separator: ":").compactMap { Int($0) }
        let c = DateComponents(year: 2026, month: 10, day: 14, hour: parts[0], minute: parts[1])
        return Calendar.current.date(from: c) ?? .now
    }

    private static func label(_ date: Date?) -> String {
        guard let date else { return "niente" }
        let c = Calendar.current.dateComponents([.day, .hour, .minute], from: date)
        let time = String(format: "%02d:%02d", c.hour ?? 0, c.minute ?? 0)
        return c.day == 14 ? time : "\(time) del \(c.day ?? 0)"
    }

    static func report() async -> [String] {
        var lines = ["BANCO DI PROVA DEL PROMEMORIA DELL'OBIETTIVO", ""]
        var passed = 0
        var body: [String] = []
        for c in cases {
            let found = GoalReminder.fireDate(moment: c.moment, checkIn: date(c.checkIn),
                                              dayMinutes: c.day, eveningMinutes: c.evening)
            let ok = label(found) == (c.expected ?? "niente")
            if ok { passed += 1 }
            body.append("\(ok ? "✓" : "✗") \(c.id) \(c.title): atteso \(c.expected ?? "niente"), trovato \(label(found))")
        }
        lines.append("Orari: \(passed) su \(cases.count) tornano")
        lines += body

        passed = 0
        body = []
        for c in goalCases {
            let found = GoalReminder.applies(to: c.make())
            if found == c.expected { passed += 1 }
            body.append("\(found == c.expected ? "✓" : "✗") \(c.id) \(c.title): atteso \(c.expected ? "sì" : "no"), trovato \(found ? "sì" : "no")")
        }
        lines += ["", "Quali obiettivi: \(passed) su \(goalCases.count) tornano"] + body

        lines += ["", "LE PAROLE"]
        for moment in [GoalPhrases.Moment.morning, .daylight, .evening, .any] {
            lines.append("    · \(moment.rawValue): «\(GoalReminder.body(for: moment))»")
        }

        lines += ["", "IN CODA SU QUESTO TELEFONO"]
        let formatter = DateFormatter()
        formatter.dateFormat = "d/M HH:mm"
        for p in await NotificationManager.pending() where p.id.hasPrefix(NotificationManager.goalID) {
            lines.append("    · \(p.id) alle \(p.nextFire.map(formatter.string) ?? "?"): «\(p.body)»")
        }
        return lines
    }

    static let fileName = "banco-promemoria.txt"

    static func write(_ lines: [String]) {
        guard let folder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else { return }
        try? lines.joined(separator: "\n").write(to: folder.appendingPathComponent(fileName), atomically: true, encoding: .utf8)
    }
}
#endif
