#if DEBUG
import Foundation

/// Il banco di prova della memoria (Fase 9, passo 5): gli storici della tabella delle mattine
/// di prova, approvata da Daniele, rifatti giorno per giorno. Per ognuno, quello che la memoria
/// deve ricordare perché i conti tornino come nella tabella.
enum MorningMemoryBench {
    enum Expectation {
        case firstDays(Bool)
        case returning(Bool)
        case yesterdaySkipped(Bool)
        case upAndDown(Bool)
        case tiringStreak(Int)
        case calm(Bool)
        case keeps(Bool)
        case choosesOwn(Bool)
        case pauseRecent(Bool)
        /// La pausa già proposta in questo periodo pesante (versione 1.1, issue #41).
        case pauseThisPeriod(Bool)
        case yesterdayWithoutGoal(Bool)
        case tomorrowFree(Bool)
        case habit(Bool)
        case reductions(Int)
        case cap(Bool)
        /// La somma dei segni della bilancia che vengono dallo storico.
        case balance(Int)

        func failure(in reading: MemoryReading) -> String? {
            func check(_ name: String, _ expected: Bool, _ found: Bool) -> String? {
                expected == found ? nil : "\(name): atteso \(expected ? "sì" : "no"), trovato \(found ? "sì" : "no")"
            }
            switch self {
            case .firstDays(let e): return check("primi giorni", e, reading.isFirstDays)
            case .returning(let e): return check("ritorno", e, reading.isReturning)
            case .yesterdaySkipped(let e): return check("ieri saltato", e, reading.yesterdaySkipped)
            case .upAndDown(let e): return check("umore su e giù", e, reading.isUpAndDown)
            case .calm(let e): return check("periodo tranquillo", e, reading.isCalmPeriod)
            case .keeps(let e): return check("tiene le proposte", e, reading.keepsProposals)
            case .choosesOwn(let e): return check("sceglie da sé", e, reading.choosesOwn)
            case .pauseRecent(let e): return check("pausa già proposta", e, reading.pauseProposedRecently)
            case .pauseThisPeriod(let e): return check("pausa già proposta in questo periodo pesante", e, reading.pauseProposedThisHeavyPeriod)
            case .yesterdayWithoutGoal(let e): return check("ieri senza obiettivo", e, reading.yesterdayWithoutGoal)
            case .tomorrowFree(let e): return check("domani giorno libero", e, reading.tomorrowIsPauseDay)
            case .habit(let e): return check("gesto da abitudine", e, !reading.habitTemplateIDs.isEmpty)
            case .cap(let e): return check("tetto a piccolo", e, reading.sizeCap != nil)
            case .tiringStreak(let e):
                return reading.tiringStreak == e ? nil : "giorni faticosi di fila: attesi \(e), trovati \(reading.tiringStreak)"
            case .reductions(let e):
                return reading.sizeReductions.count == e ? nil : "motivi per una misura in meno: attesi \(e), trovati \(reading.sizeReductions.count)"
            case .balance(let e):
                let sum = reading.balanceSigns.reduce(0) { $0 + $1.weight }
                return sum == e ? nil : "bilancia dallo storico: attesa \(e), trovata \(sum)"
            }
        }
    }

    struct Case {
        let id: String
        let title: String
        let days: [MorningMemory.Day]
        let profile: MorningMemory.Profile
        let expected: [Expectation]
    }

    struct Result {
        let id: String
        let title: String
        let reading: MemoryReading
        let failures: [String]
        var passed: Bool { failures.isEmpty }
    }

    // MARK: - Costruire gli storici

    /// Un giorno fisso, così il banco dà sempre lo stesso risultato: giovedì 1 ottobre 2026.
    static let today: Date = {
        var components = DateComponents()
        components.year = 2026; components.month = 10; components.day = 1
        return Calendar.current.date(from: components) ?? .now
    }()

    private static func date(_ daysAgo: Int) -> Date {
        Calendar.current.date(byAdding: .day, value: -daysAgo, to: today) ?? today
    }

    /// «Dieci minuti di stretching a inizio giornata.»: la stessa frase del file, così anche il
    /// motore la riconosce come data di recente.
    static let stretching = GoalPhrases.uuid(for: "corpo-03")

    /// Un giorno con risposta. `valence` 0…1, `evening` colore della sera, `goal` com'è andato.
    private static func day(_ daysAgo: Int, valence: Double?, evening: MoodColor? = nil, story: String? = nil,
                            eveningWords: String? = nil, goal: MorningMemory.Day.Goal?) -> MorningMemory.Day {
        var day = MorningMemory.Day(date: date(daysAgo))
        day.hasMorningStory = true
        day.morningValence = valence
        day.morningColor = valence.map { MoodScale.moodColor(for: $0) }
        day.eveningColor = evening
        day.story = story
        day.eveningWords = eveningWords
        day.goal = goal
        return day
    }

    private static func kept(done: Bool, template: UUID? = nil) -> MorningMemory.Day.Goal {
        .init(mode: .direct, source: .appPhrase, outcome: "appWritesGoal", completed: done, templateID: template ?? UUID(),
              category: "calma", size: .small)
    }
    private static func changedToOwn(done: Bool) -> MorningMemory.Day.Goal {
        .init(mode: .userWritten, source: .typed, outcome: "appWritesGoal", completed: done, rerolls: 2)
    }
    /// La pausa proposta e presa: niente obiettivo quel giorno.
    private static var pauseTaken: MorningMemory.Day.Goal {
        .init(mode: .pause, source: nil, outcome: MorningMemory.pauseProposedOutcome, completed: false)
    }
    private static func typed(done: Bool) -> MorningMemory.Day.Goal {
        .init(mode: .userWritten, source: .typed, outcome: "userWritesGoal", completed: done)
    }

    private static func profile(_ motivation: OnboardingMotivation, _ freeTime: OnboardingFreeTime, created daysAgo: Int) -> MorningMemory.Profile {
        .init(creationDate: date(daysAgo), motivation: motivation, freeTime: freeTime, pauseWeekday: nil)
    }

    /// Settimane tranquille: umore buono, tiene le proposte e le fa, sere leggere.
    private static func calmWeeks(from start: Int, to end: Int, skipping: Set<Int> = []) -> [MorningMemory.Day] {
        (end...start).reversed().filter { !skipping.contains($0) }.map { ago in
            day(ago, valence: 0.7 + Double(ago % 3) * 0.05, evening: .leggero, goal: kept(done: ago % 7 != 3))
        }
    }

    static let cases: [Case] = [
        Case(id: "A", title: "Primi giorni: giorno 3, due risposte finora",
             days: [day(2, valence: 0.5, goal: typed(done: true)),
                    day(1, valence: 0.55, evening: .nonSaprei, goal: kept(done: true))],
             profile: profile(.moreConsistent, .someGaps, created: 3),
             expected: [.firstDays(true), .cap(true), .reductions(0), .yesterdaySkipped(false), .balance(-1)]),

        Case(id: "B", title: "Settimana tranquilla: tiene le proposte e le fa",
             days: calmWeeks(from: 18, to: 1),
             profile: profile(.change, .oneGoodHour, created: 19),
             expected: [.firstDays(false), .keeps(true), .calm(true), .upAndDown(false), .reductions(0), .balance(1)]),

        Case(id: "C", title: "Due giorni pesanti, umore su e giù, ieri obiettivo non fatto",
             days: (3...30).reversed().map { ago in
                 // Due settimane che alternano giorni leggeri e pesanti, e obiettivi fatti a metà.
                 let heavy = ago % 3 == 1
                 return day(ago, valence: heavy ? 0.25 : 0.7, evening: heavy ? .pesante : .leggero,
                            goal: kept(done: ago % 2 == 0))
             } + [day(2, valence: 0.2, evening: .pesante, goal: kept(done: false)),
                  day(1, valence: 0.15, evening: .pesante, story: "Stanca morta, non ce la faccio.", goal: kept(done: false))],
             profile: profile(.moreCommitted, .someGaps, created: 35),
             expected: [.upAndDown(true), .tiringStreak(2), .calm(false), .keeps(false), .choosesOwn(false),
                        .reductions(2), .balance(-1)]),

        Case(id: "S07", title: "Il giorno dopo un giorno saltato, tenuto con lo scudo",
             days: calmWeeks(from: 18, to: 2) + [{ var d = MorningMemory.Day(date: date(1)); d.shielded = true; return d }()],
             profile: profile(.change, .oneGoodHour, created: 19),
             expected: [.yesterdaySkipped(true), .keeps(true), .calm(true), .reductions(1), .balance(0)]),

        Case(id: "S08", title: "Il ritorno dopo dodici giorni",
             days: calmWeeks(from: 30, to: 13),
             profile: profile(.moreConsistent, .someGaps, created: 31),
             expected: [.returning(true), .cap(true), .firstDays(false), .balance(-1)]),

        Case(id: "S09", title: "Chi preferisce scegliere da sé",
             // Ieri ha fatto il suo obiettivo: la tabella di ieri non dice niente, quindi nessuna misura in meno.
             days: (1...24).reversed().map { ago in
                 switch ago % 3 {
                 case 0: day(ago, valence: 0.6, goal: changedToOwn(done: true))
                 case 1: day(ago, valence: 0.6, goal: typed(done: ago % 4 != 3))
                 default: day(ago, valence: 0.6, goal: kept(done: ago % 5 == 0))
                 }
             },
             profile: profile(.change, .someGaps, created: 25),
             expected: [.choosesOwn(true), .keeps(false), .balance(-2)]),

        Case(id: "S11", title: "Il gesto fatto più volte (non torna: la costanza non è ripetere)",
             days: calmWeeks(from: 20, to: 11) + [8, 6, 4].map { day($0, valence: 0.7, evening: .leggero, goal: kept(done: true, template: stretching)) }
                + [10, 9, 7, 5, 3, 2, 1].map { day($0, valence: 0.7, evening: .leggero, goal: kept(done: true)) },
             profile: profile(.moreConsistent, .someGaps, created: 21),
             expected: [.habit(true), .keeps(true), .balance(1)]),

        Case(id: "S12", title: "La pausa è già stata proposta quattro giorni fa",
             days: calmWeeks(from: 20, to: 6) + [
                 day(5, valence: 0.3, evening: .pesante, goal: kept(done: false)),
                 day(4, valence: 0.2, evening: .pesante,
                     goal: .init(mode: .direct, source: .appPhrase, outcome: MorningMemory.pauseProposedOutcome, completed: false)),
                 day(3, valence: 0.45, evening: .nonSaprei, goal: kept(done: true)),
                 day(2, valence: 0.2, evening: .pesante, goal: kept(done: false)),
                 day(1, valence: 0.25, evening: .pesante, goal: kept(done: false))],
             profile: profile(.moreConsistent, .someGaps, created: 21),
             expected: [.pauseRecent(true), .pauseThisPeriod(true), .tiringStreak(2), .calm(false)]),

        // La pausa una volta per periodo pesante, e mai attaccata a un altro giorno senza
        // obiettivo (versione 1.1 del motore, issue #41, 10 novembre 2026).
        Case(id: "P1", title: "Pausa proposta dieci giorni fa, e il periodo pesante non è finito",
             days: calmWeeks(from: 24, to: 13) + (1...12).reversed().map { ago in
                 day(ago, valence: 0.2, evening: .pesante,
                     goal: ago == 10 ? pauseTaken : kept(done: false))
             },
             profile: profile(.moreConsistent, .someGaps, created: 25),
             expected: [.pauseRecent(false), .pauseThisPeriod(true), .tiringStreak(12), .yesterdayWithoutGoal(false)]),

        Case(id: "P2", title: "Pausa proposta dodici giorni fa, poi tre giorni buoni: è un periodo nuovo",
             days: calmWeeks(from: 24, to: 15) + [14, 13].map { day($0, valence: 0.2, evening: .pesante, goal: kept(done: false)) }
                + [day(12, valence: 0.2, evening: .pesante, goal: pauseTaken)]
                + [11, 10, 9, 8, 7, 6].map { day($0, valence: 0.2, evening: .pesante, goal: kept(done: false)) }
                + [5, 4, 3].map { day($0, valence: 0.7, evening: .leggero, goal: kept(done: true)) }
                + [2, 1].map { day($0, valence: 0.2, evening: .pesante, goal: kept(done: false)) },
             profile: profile(.moreConsistent, .someGaps, created: 25),
             expected: [.pauseRecent(false), .pauseThisPeriod(false), .tiringStreak(2)]),

        Case(id: "P3", title: "Due giorni buoni non bastano a chiudere il periodo pesante",
             days: calmWeeks(from: 24, to: 15) + [14, 13].map { day($0, valence: 0.2, evening: .pesante, goal: kept(done: false)) }
                + [day(12, valence: 0.2, evening: .pesante, goal: pauseTaken)]
                + [11, 10, 9, 8, 7, 6, 5].map { day($0, valence: 0.2, evening: .pesante, goal: kept(done: false)) }
                + [4, 3].map { day($0, valence: 0.7, evening: .leggero, goal: kept(done: true)) }
                + [2, 1].map { day($0, valence: 0.2, evening: .pesante, goal: kept(done: false)) },
             profile: profile(.moreConsistent, .someGaps, created: 25),
             expected: [.pauseThisPeriod(true), .tiringStreak(2)]),

        Case(id: "P4", title: "Ieri «Per oggi niente» dopo un fatto grave, in giorni pesanti",
             days: calmWeeks(from: 20, to: 4) + [3, 2].map { day($0, valence: 0.2, evening: .pesante, goal: kept(done: false)) }
                + [day(1, valence: 0.15, evening: .pesante,
                       goal: .init(mode: .pause, source: nil, outcome: CheckInOutcome.grave.rawValue, completed: false))],
             profile: profile(.moreConsistent, .someGaps, created: 21),
             expected: [.yesterdayWithoutGoal(true), .pauseThisPeriod(false), .tiringStreak(3)]),

        Case(id: "P5", title: "Giorni pesanti, e domani è il giorno libero",
             days: calmWeeks(from: 20, to: 3) + [2, 1].map { day($0, valence: 0.2, evening: .pesante, goal: kept(done: false)) },
             profile: .init(creationDate: date(21), motivation: .moreConsistent, freeTime: .someGaps,
                            pauseWeekday: Calendar.current.component(.weekday, from: date(-1))),
             expected: [.tomorrowFree(true), .yesterdayWithoutGoal(false), .pauseThisPeriod(false), .tiringStreak(2)]),

        Case(id: "P6", title: "Giorni pesanti, e il giorno libero è lontano",
             days: calmWeeks(from: 20, to: 3) + [2, 1].map { day($0, valence: 0.2, evening: .pesante, goal: kept(done: false)) },
             profile: .init(creationDate: date(21), motivation: .moreConsistent, freeTime: .someGaps,
                            pauseWeekday: Calendar.current.component(.weekday, from: date(-4))),
             expected: [.tomorrowFree(false), .yesterdayWithoutGoal(false), .pauseThisPeriod(false), .tiringStreak(2)]),

        // La sera senza «Piena» (5 ottobre 2026, algoritmo.md sezione 17): le parole di tensione
        // della sera la fanno contare come pesante.
        Case(id: "T1", title: "Ieri sera parole di tensione, cursore a metà",
             days: calmWeeks(from: 18, to: 2) + [day(1, valence: 0.6, evening: .nonSaprei,
                                                     eveningWords: "Giornata agitata, ho l'ansia per domani.", goal: kept(done: true))],
             profile: profile(.change, .oneGoodHour, created: 19),
             expected: [.reductions(1), .tiringStreak(1), .calm(true)]),

        Case(id: "T2", title: "Ieri sera parole di tensione, cursore su «bene»",
             days: calmWeeks(from: 18, to: 2) + [day(1, valence: 0.7, evening: .leggero,
                                                     eveningWords: "Bene, anche se ero un po' in ansia per il colloquio.", goal: kept(done: true))],
             profile: profile(.change, .oneGoodHour, created: 19),
             expected: [.reductions(1), .tiringStreak(1)]),

        Case(id: "T3", title: "Ieri sera la tensione è negata",
             days: calmWeeks(from: 18, to: 2) + [day(1, valence: 0.7, evening: .leggero,
                                                     eveningWords: "Non ero per niente agitata, è andata bene.", goal: kept(done: true))],
             profile: profile(.change, .oneGoodHour, created: 19),
             expected: [.reductions(0), .tiringStreak(0)]),

        Case(id: "T4", title: "Ieri sera pesante e tesa: una misura in meno sola",
             days: calmWeeks(from: 18, to: 2) + [day(1, valence: 0.6, evening: .pesante,
                                                     eveningWords: "Tesa tutto il giorno.", goal: kept(done: true))],
             profile: profile(.change, .oneGoodHour, created: 19),
             expected: [.reductions(1), .tiringStreak(1)]),

        Case(id: "T5", title: "Due sere tese di fila contano come giorni faticosi",
             days: calmWeeks(from: 18, to: 3) + [
                 day(2, valence: 0.6, evening: .nonSaprei, eveningWords: "Nervosa per tutta la giornata.", goal: kept(done: true)),
                 day(1, valence: 0.6, evening: .nonSaprei, eveningWords: "Ancora agitata, non riesco a staccare.", goal: kept(done: true))],
             profile: profile(.change, .oneGoodHour, created: 19),
             expected: [.reductions(1), .tiringStreak(2)]),

        // Il supporto rallenta, come un giorno saltato (versione 1.0, decisione 2, 4 novembre 2026).
        Case(id: "V1", title: "Ieri la pagina di supporto, dopo settimane tranquille",
             days: calmWeeks(from: 18, to: 2) + [withSupport(day(1, valence: 0.7, evening: .leggero, goal: kept(done: true)))],
             profile: profile(.change, .oneGoodHour, created: 19),
             expected: [.yesterdaySkipped(false), .reductions(1), .tiringStreak(1), .calm(true), .balance(0)]),

        Case(id: "V2", title: "Tre giorni di fila con la pagina di supporto",
             days: calmWeeks(from: 18, to: 4) + [3, 2, 1].map { withSupport(day($0, valence: 0.7, evening: .leggero, goal: kept(done: true))) },
             profile: profile(.change, .oneGoodHour, created: 19),
             expected: [.tiringStreak(3), .calm(false), .reductions(1), .balance(0)]),

        Case(id: "V3", title: "La pagina di supporto due giorni fa: oggi tutto come prima",
             days: calmWeeks(from: 18, to: 3) + [withSupport(day(2, valence: 0.7, evening: .leggero, goal: kept(done: true))),
                                                 day(1, valence: 0.7, evening: .leggero, goal: kept(done: true))],
             profile: profile(.change, .oneGoodHour, created: 19),
             expected: [.reductions(0), .tiringStreak(0), .calm(true), .balance(1)]),
    ]

    private static func withSupport(_ day: MorningMemory.Day) -> MorningMemory.Day {
        var day = day
        day.supportShown = true
        return day
    }

    static func run() -> [Result] {
        cases.map { testCase in
            let reading = MorningMemory.read(days: testCase.days, profile: testCase.profile, today: today)
            return Result(id: testCase.id, title: testCase.title, reading: reading,
                          failures: testCase.expected.compactMap { $0.failure(in: reading) })
        }
    }

    static func report() -> [String] {
        let results = run()
        var lines = ["BANCO DI PROVA DELLA MEMORIA", "",
                     "Storici della tabella: \(results.filter(\.passed).count) su \(results.count) tornano", ""]
        for result in results {
            lines.append("\(result.passed ? "✓" : "✗") \(result.id) \(result.title)")
            lines += result.failures.map { "    ✗ \($0)" }
            lines += result.reading.summary.map { "    · \($0)" }
        }
        return lines
    }

    static let fileName = "banco-memoria.txt"

    static func write(_ lines: [String]) {
        guard let folder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else { return }
        try? lines.joined(separator: "\n").write(to: folder.appendingPathComponent(fileName), atomically: true, encoding: .utf8)
    }
}
#endif
