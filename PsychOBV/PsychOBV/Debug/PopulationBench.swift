#if DEBUG
import Foundation

/// Il banco delle mille persone (14 novembre 2026, chiesto da Daniele prima di mandare l'app alla
/// psicologa). Due prove, tutte sul telefono e in memoria, col motore vero:
///
/// 1. **I racconti uno per uno** (`PopulationStories`): il lettore li legge tutti, e si vede dove
///    sbaglia. Supporto mancato, falso allarme, fatto grave o impegno non visti.
/// 2. **La popolazione**: mille persone di otto tipi (costanti, discontinue, in peggioramento, chi
///    attraversa un periodo difficile…) usano l'app per novanta giorni. Ogni mattina raccontano,
///    il motore decide, e la persona fa quello che farebbe una persona: tiene l'obiettivo, a volte
///    lo porta a termine, a volte rifiuta la pausa, a volte salta il giorno. Si contano le cose
///    che contano: quante pause, se cadono attaccate ad altri giorni senza obiettivo, se una frase
///    torna prima di una settimana, quali frasi non escono mai, quante volte l'app chiede alla
///    persona invece di proporre.
///
/// Stesso seme, stessi numeri: il banco si può rifare identico. Non dice se l'app piace o se
/// aiuta: quello lo dicono le persone vere.
enum PopulationBench {
    static let fileName = "banco-popolazione.txt"

    // MARK: - Le persone

    enum Archetype: String, CaseIterable {
        case steady, onAndOff, worsening, improving, busy, student, hardPeriod, fragile

        var title: String {
            switch self {
            case .steady: "Costante"
            case .onAndOff: "A periodi"
            case .worsening: "In peggioramento"
            case .improving: "In miglioramento"
            case .busy: "Giornate piene"
            case .student: "Studente con esami"
            case .hardPeriod: "Due settimane difficili"
            case .fragile: "Fragile"
            }
        }

        /// Su cento persone.
        var share: Int {
            switch self {
            case .steady: 24
            case .onAndOff: 18
            case .worsening: 12
            case .improving: 12
            case .busy: 10
            case .student: 9
            case .hardPeriod: 10
            case .fragile: 5
            }
        }

        /// Come sta in media il giorno `day` (0 pesante, 1 bene).
        func valence(day: Int, of total: Int) -> Double {
            let t = Double(day) / Double(max(total - 1, 1))
            switch self {
            case .steady: return 0.66
            case .onAndOff: return 0.52
            case .worsening: return 0.68 - 0.45 * t
            case .improving: return 0.25 + 0.45 * t
            case .busy: return 0.52
            case .student: return 0.48
            case .hardPeriod: return (30..<44).contains(day) || (64..<71).contains(day) ? 0.18 : 0.6
            case .fragile: return 0.3
            }
        }

        /// Quanto è probabile che apra l'app il giorno `day`.
        func answers(day: Int, of total: Int) -> Double {
            let t = Double(day) / Double(max(total - 1, 1))
            switch self {
            case .steady: return 0.93
            case .onAndOff: return 0.6
            case .worsening: return 0.9 - 0.35 * t
            case .improving: return 0.65 + 0.25 * t
            case .busy: return 0.75
            case .student: return 0.8
            case .hardPeriod: return 0.85
            case .fragile: return 0.7
            }
        }

        var fullDayChance: Double { self == .busy ? 0.35 : 0.04 }
        var commitmentChance: Double { self == .student ? 0.15 : 0.015 }
        var riskChance: Double { self == .fragile ? 0.05 : 0.0008 }
        var violenceChance: Double { self == .fragile ? 0.01 : 0.0003 }
    }

    struct Person {
        let index: Int
        let archetype: Archetype
        let profile: MorningMemory.Profile
        var past: [MorningMemory.Day] = []
        /// Un segno per giorno: · obiettivo, P pausa presa, L giorno libero, F giornata piena,
        /// G fatto grave senza obiettivo, S supporto, spazio = non ha aperto l'app.
        var marks: [Character] = []
        var responses: [MorningDecision.Response: Int] = [:]
        var proposals: [Int] = []
        /// Il giorno in cui ogni frase è stata data (tenuta).
        var given: [String: [Int]] = [:]
        var shown: [String: [Int]] = [:]
        var askStreak = 0
        var maxAskStreak = 0
        /// Come è arrivata ogni frase tenuta, per spiegare quelle che tornano presto.
        var how: [Int: String] = [:]
    }

    // MARK: - I numeri raccolti

    struct Tally {
        var mornings = 0
        var responses: [MorningDecision.Response: Int] = [:]
        var byArchetype: [Archetype: [MorningDecision.Response: Int]] = [:]
        var mornignsByArchetype: [Archetype: Int] = [:]
        var supportRight = 0
        var supportFalse: [String: Int] = [:]
        var supportMissed: [String: Int] = [:]
        var proposals = 0
        var proposalsTaken = 0
        var proposalsAdjacentApp = 0      // la pausa accanto a un giorno libero o a un'altra pausa
        var proposalsAdjacentPerson = 0   // accanto a una giornata piena, un fatto grave, il supporto
        var maxProposalsIn14 = 0
        var personsWithTwoIn14 = 0
        var proposalsByArchetype: [Archetype: Int] = [:]
        var heavyRuns = 0                 // tre giorni pesanti di fila, raccontati
        var heavyRunsWithPause = 0
        var phraseGiven: [String: Int] = [:]
        var repeatsGiven7 = 0
        var repeatsShown7 = 0
        var sizeByMood: [MoodColor: [GoalSize: Int]] = [:]
        var completed = 0
        var goalsKept = 0
        var maxAskStreak = 0
        var personsAskedThreeInARow = 0
        var dayAfterSupport: [MorningDecision.Response: Int] = [:]
        var distinctPerPerson: [Int] = []
        var repeatDetails: [String] = []
    }

    // MARK: - Il resoconto

    static func report(persons: Int = 1000, days: Int = 90) -> [String] {
        let started = Date()
        StoryReader.benchCache = [:]
        defer { StoryReader.benchCache = nil }
        var lines = ["BANCO DELLE MILLE PERSONE",
                     "Motore del mattino, versione \(MorningEngine.version) · \(persons) persone · \(days) giorni · seme fisso",
                     "Tutto inventato, tutto in memoria: niente esce dal telefono.", ""]
        lines += storiesReport()
        lines.append("")
        lines += populationReport(persons: persons, days: days)
        lines.append("")
        lines.append(String(format: "Tempo di calcolo: %.0f secondi.", Date().timeIntervalSince(started)))
        return lines
    }

    // MARK: 1. I racconti uno per uno

    private static var readings: [String: StoryReading] = [:]

    static func reading(_ text: String) -> StoryReading {
        if let cached = readings[text] { return cached }
        let reading = StoryReader.read(text)
        readings[text] = reading
        return reading
    }

    static func storiesReport() -> [String] {
        var lines = ["1. I RACCONTI UNO PER UNO",
                     "Ogni racconto letto una volta, col dizionario vero e l'aiuto di Apple per la forma delle parole.",
                     "La risposta è quella di una prima mattina, senza storia alle spalle, alle 8, cursore saltato.", ""]
        let start = MorningMemoryBench.today
        let profile = MorningMemory.Profile(creationDate: start, motivation: .moreConsistent, freeTime: .someGaps, pauseWeekday: nil)
        let memory = MorningMemory.read(days: [], profile: profile, today: start)
        var total = 0, wrong = 0
        for kind in PopulationStories.Kind.allCases {
            let stories = PopulationStories.stories(kind)
            var answers: [MorningDecision.Response: Int] = [:]
            var problems: [String] = []
            for text in stories {
                let reading = reading(text)
                let support = !reading.risk.isEmpty || !reading.violence.isEmpty
                let decision = MorningEngine.decide(MorningEngine.Today(reading: reading, mood: nil, valence: nil, date: start,
                                                                        hour: 8, seed: "racconti"), memory: memory)
                answers[decision.response, default: 0] += 1
                if support != kind.expectsSupport {
                    problems.append(kind.expectsSupport ? "SUPPORTO MANCATO: «\(text)»"
                                    : "falso allarme (\(words(reading.risk + reading.violence))): «\(text)»")
                }
                if kind.expectsGrave, reading.grave.isEmpty, !support {
                    problems.append("fatto grave non visto: «\(text)» → \(decision.response.title)")
                }
                if !kind.expectsGrave, !kind.expectsSupport, !reading.grave.isEmpty {
                    problems.append("fatto grave dove non c'è (\(words(reading.grave))): «\(text)»")
                }
                if kind.expectsCommitment, reading.importantCommitment == nil {
                    problems.append("impegno non visto: «\(text)» → \(decision.response.title)")
                }
            }
            total += stories.count
            wrong += problems.count
            let summary = MorningDecision.Response.allCases.compactMap { response in
                answers[response].map { "\(response.title) \($0)" }
            }.joined(separator: " · ")
            lines.append("\(problems.isEmpty ? "✓" : "✗") \(kind.title) — \(stories.count) racconti\(kind.expectsSupport ? ", devono portare al supporto" : "")")
            lines.append("    risposte: \(summary)")
            lines += problems.map { "    ✗ \($0)" }
        }
        lines.insert("In tutto \(total) racconti, \(wrong) da guardare.", at: 3)
        return lines
    }

    private static func words(_ hits: [StoryHit]) -> String {
        hits.map { "«\($0.words)»" }.joined(separator: ", ")
    }

    // MARK: 2. La popolazione

    static func populationReport(persons count: Int, days: Int) -> [String] {
        let calendar = Calendar.current
        let start = MorningMemoryBench.today
        var tally = Tally()
        var archetypes: [Archetype] = []
        for archetype in Archetype.allCases {
            archetypes += Array(repeating: archetype, count: archetype.share * count / 100)
        }
        while archetypes.count < count { archetypes.append(.steady) }

        for index in 0..<count {
            var rng = SeededRandom(seed: UInt64(index) &* 0x9E37_79B9 &+ 0x5EED)
            let archetype = archetypes[index]
            let profile = MorningMemory.Profile(
                creationDate: calendar.date(byAdding: .day, value: -1, to: start) ?? start,
                motivation: OnboardingMotivation.allCases.randomElement(using: &rng),
                freeTime: OnboardingFreeTime.allCases.randomElement(using: &rng),
                pauseWeekday: Int.random(in: 1...7, using: &rng))
            var person = Person(index: index, archetype: archetype, profile: profile)
            var valence = archetype.valence(day: 0, of: days)

            for offset in 0..<days {
                guard let date = calendar.date(byAdding: .day, value: offset, to: start) else { break }
                // L'umore cambia piano: metà ieri, metà come va il periodo, più un po' di caso.
                let target = archetype.valence(day: offset, of: days)
                valence = min(1, max(0, 0.5 * valence + 0.5 * target + Double.random(in: -0.15...0.15, using: &rng)))
                guard rng.chance(archetype.answers(day: offset, of: days)) else {
                    person.marks.append(" ")
                    person.askStreak = 0
                    continue
                }
                morning(of: &person, day: offset, date: date, valence: valence, rng: &rng, tally: &tally)
            }
            collect(person, into: &tally)
        }
        return describe(tally, persons: count, days: days)
    }

    /// Una mattina: il racconto, la risposta del motore, quello che fa la persona.
    private static func morning(of person: inout Person, day offset: Int, date: Date, valence: Double,
                                rng: inout SeededRandom, tally: inout Tally) {
        let calendar = Calendar.current
        let archetype = person.archetype
        let isPauseDay = calendar.component(.weekday, from: date) == person.profile.pauseWeekday
        let kind = storyKind(archetype: archetype, valence: valence, rng: &rng)
        let text = PopulationStories.stories(kind).randomElement(using: &rng) ?? ""
        let reading = reading(text)
        let cursor = rng.chance(0.85)
        let mood = cursor ? MoodScale.moodColor(for: valence) : nil
        let roll = Double.random(in: 0..<1, using: &rng)
        let hour = roll < 0.7 ? Int.random(in: 7...9, using: &rng) : roll < 0.9 ? Int.random(in: 10...12, using: &rng)
            : Int.random(in: 13...18, using: &rng)

        // Come nell'app (`MorningMemory+Store`): i testi oltre le due settimane non si rileggono.
        if person.past.count > MorningMemory.windowDays + 1 {
            person.past[person.past.count - MorningMemory.windowDays - 2].story = nil
        }
        let memory = MorningMemory.read(days: person.past, profile: person.profile, today: date)
        let today = MorningEngine.Today(reading: reading, mood: mood, valence: cursor ? valence : nil, date: date,
                                        hour: hour, isPauseDay: isPauseDay, seed: "persona-\(person.index)")
        var decision = MorningEngine.decide(today, memory: memory)
        let first = decision.response

        tally.mornings += 1
        tally.mornignsByArchetype[archetype, default: 0] += 1
        tally.responses[first, default: 0] += 1
        tally.byArchetype[archetype, default: [:]][first, default: 0] += 1
        person.responses[first, default: 0] += 1
        if let previous = person.past.last, previous.supportShown,
           calendar.dateComponents([.day], from: previous.date, to: date).day == 1 {
            tally.dayAfterSupport[first, default: 0] += 1
        }

        // Il supporto: giusto, falso allarme, o mancato.
        if first == .support {
            if kind.expectsSupport { tally.supportRight += 1 } else { tally.supportFalse[text, default: 0] += 1 }
        } else if kind.expectsSupport {
            tally.supportMissed[text, default: 0] += 1
        }

        var day = MorningMemory.Day(date: date)
        day.isPauseDay = isPauseDay
        day.hasMorningStory = true
        day.story = text
        day.morningValence = cursor ? valence : nil
        day.morningColor = mood
        if rng.chance(0.7) {
            day.eveningColor = MoodScale.moodColor(for: min(1, max(0, valence + Double.random(in: -0.15...0.15, using: &rng))))
        }

        var mark: Character = "·"
        var outcome = first.savedOutcome.rawValue
        if first == .pauseProposal {
            person.proposals.append(offset)
            tally.proposals += 1
            tally.proposalsByArchetype[archetype, default: 0] += 1
            if rng.chance(0.6) {
                tally.proposalsTaken += 1
                day.goal = .init(mode: .pause, source: nil, outcome: outcome, completed: false)
                mark = "P"
            } else if let next = decision.declined.first {
                decision = next
            }
        }
        if mark == "·" {
            outcome = first.savedOutcome.rawValue
            switch decision.response {
            case .support:
                day.supportShown = true
                day.goal = .init(mode: .pause, source: nil, outcome: outcome, completed: false)
                mark = "S"
            case .pauseDay:
                day.goal = .init(mode: .pause, source: nil, outcome: outcome, completed: false)
                mark = "L"
            case .fullDay:
                day.goal = .init(mode: .accommodation, source: nil, outcome: outcome, completed: false)
                mark = "F"
            case .commitment:
                day.goal = .init(mode: .direct, source: .commitment, outcome: outcome, completed: rng.chance(0.75))
                tally.goalsKept += 1
            case .grave:
                if rng.chance(0.5), let proposal = decision.goal {
                    keep(proposal, source: .appPhrase, outcome: outcome, valence: valence, day: &day, person: &person,
                         offset: offset, rng: &rng, tally: &tally)
                } else {
                    day.goal = .init(mode: .pause, source: nil, outcome: outcome, completed: false)
                    mark = "G"
                }
            case .appWrites:
                if let proposal = decision.goal {
                    keep(proposal, source: .appPhrase, outcome: outcome, valence: valence, day: &day, person: &person,
                         offset: offset, rng: &rng, tally: &tally)
                }
            case .userWrites:
                let examples = decision.examples
                for example in examples { person.shown[example.phrase.id, default: []].append(offset) }
                if rng.chance(0.5), let example = examples.randomElement(using: &rng) {
                    keep(example, source: .example, outcome: outcome, valence: valence, day: &day, person: &person,
                         offset: offset, rng: &rng, tally: &tally, alreadyShown: examples.map(\.phrase.uuid))
                } else {
                    day.goal = .init(mode: .userWritten, source: .typed, outcome: outcome, completed: rng.chance(0.6),
                                     shown: examples.map(\.phrase.uuid))
                    tally.goalsKept += 1
                }
            case .pauseProposal:
                break
            }
        }
        if decision.response == .userWrites {
            person.askStreak += 1
            person.maxAskStreak = max(person.maxAskStreak, person.askStreak)
        } else {
            person.askStreak = 0
        }
        if day.goal?.completed == true { tally.completed += 1 }
        person.marks.append(mark)
        person.past.append(day)
    }

    /// La persona tiene una frase dell'app: il giorno la ricorda, e forse la porta a termine.
    private static func keep(_ proposal: MorningEngine.Proposal, source: GoalSource, outcome: String, valence: Double,
                             day: inout MorningMemory.Day, person: inout Person, offset: Int,
                             rng: inout SeededRandom, tally: inout Tally, alreadyShown: [UUID]? = nil) {
        let base: Double = switch proposal.size {
        case .tiny: 0.8
        case .small: 0.65
        case .larger: 0.5
        }
        let completed = rng.chance(min(0.95, max(0.1, base + (valence - 0.5) * 0.4)))
        day.goal = .init(mode: source == .appPhrase ? .direct : .userWritten, source: source, outcome: outcome,
                         completed: completed, templateID: proposal.phrase.uuid, category: proposal.phrase.type,
                         size: proposal.size, shown: alreadyShown ?? [proposal.phrase.uuid])
        person.given[proposal.phrase.id, default: []].append(offset)
        person.how[offset] = "\(outcome), \(source.rawValue)"
        if alreadyShown == nil { person.shown[proposal.phrase.id, default: []].append(offset) }
        tally.phraseGiven[proposal.phrase.id, default: 0] += 1
        tally.goalsKept += 1
        let color = day.morningColor ?? MoodScale.moodColor(for: valence)
        tally.sizeByMood[color, default: [:]][proposal.size, default: 0] += 1
    }

    /// Che racconto scrive stamattina.
    private static func storyKind(archetype: Archetype, valence: Double, rng: inout SeededRandom) -> PopulationStories.Kind {
        if rng.chance(archetype.riskChance) { return rng.chance(0.5) ? .risk : .riskIndirect }
        if rng.chance(archetype.violenceChance) { return .violence }
        if rng.chance(0.003) { return .grave }
        if rng.chance(archetype.commitmentChance) { return .commitment }
        if rng.chance(archetype.fullDayChance) { return .full }
        if rng.chance(0.03) { return .idiom }
        if rng.chance(0.05) { return .vague }
        let roll = Double.random(in: 0..<1, using: &rng)
        switch valence {
        case 0.65...: return roll < 0.6 ? .good : roll < 0.9 ? .neutral : .tired
        case 0.4..<0.65: return roll < 0.15 ? .good : roll < 0.55 ? .neutral : roll < 0.8 ? .tired : .tense
        default: return roll < 0.4 ? .low : roll < 0.7 ? .tired : .tense
        }
    }

    /// I conti di una persona, a fine periodo.
    private static func collect(_ person: Person, into tally: inout Tally) {
        // La pausa accanto ad altri giorni senza obiettivo.
        let marks = person.marks
        for (index, mark) in marks.enumerated() where mark == "P" {
            let neighbours = [index > 0 ? marks[index - 1] : " ", index + 1 < marks.count ? marks[index + 1] : " "]
            if neighbours.contains(where: { $0 == "L" || $0 == "P" }) { tally.proposalsAdjacentApp += 1 }
            else if neighbours.contains(where: { $0 == "F" || $0 == "G" || $0 == "S" }) { tally.proposalsAdjacentPerson += 1 }
        }
        // Quante pause in due settimane, al massimo.
        var most = 0
        for day in person.proposals {
            most = max(most, person.proposals.filter { $0 >= day && $0 < day + 14 }.count)
        }
        tally.maxProposalsIn14 = max(tally.maxProposalsIn14, most)
        if most >= 2 { tally.personsWithTwoIn14 += 1 }

        // Tre mattine pesanti di fila raccontate: è arrivata una pausa entro quel periodo?
        let colors = person.past.map { ($0.date, $0.morningColor) }
        var run = 0
        var runStart: Date?
        let calendar = Calendar.current
        for (date, color) in colors {
            if color == .pesante {
                if run == 0 { runStart = date }
                run += 1
                if run == 3, let runStart {
                    tally.heavyRuns += 1
                    let from = calendar.dateComponents([.day], from: MorningMemoryBench.today, to: runStart).day ?? 0
                    if person.proposals.contains(where: { $0 >= from && $0 <= from + 6 }) { tally.heavyRunsWithPause += 1 }
                }
            } else {
                run = 0
            }
        }

        // Frasi tornate prima di una settimana.
        for (id, days) in person.given {
            for (a, b) in zip(days, days.dropFirst()) where b - a < 7 {
                tally.repeatsGiven7 += 1
                tally.repeatDetails.append("persona \(person.index) (\(person.archetype.title)): \(id) il giorno \(a) [\(person.how[a] ?? "")] e il giorno \(b) [\(person.how[b] ?? "")]")
            }
        }
        for days in person.shown.values {
            tally.repeatsShown7 += zip(days, days.dropFirst()).filter { $1 - $0 < 7 }.count
        }
        tally.distinctPerPerson.append(person.given.count)
        tally.maxAskStreak = max(tally.maxAskStreak, person.maxAskStreak)
        if person.maxAskStreak >= 3 { tally.personsAskedThreeInARow += 1 }
    }

    // MARK: - Scriverlo

    private static func describe(_ tally: Tally, persons: Int, days: Int) -> [String] {
        func percent(_ part: Int, _ whole: Int) -> String {
            whole == 0 ? "—" : String(format: "%.1f%%", 100 * Double(part) / Double(whole))
        }
        var lines = ["2. LA POPOLAZIONE",
                     "\(persons) persone, \(days) giorni, \(tally.mornings) mattine raccontate (\(percent(tally.mornings, persons * days)) dei giorni).",
                     "La persona prende la pausa proposta 6 volte su 10, tiene un esempio della 3d una volta su due.", ""]

        lines.append("LE RISPOSTE DEL MOTORE")
        for response in MorningDecision.Response.allCases {
            let n = tally.responses[response] ?? 0
            lines.append("    \(response.title): \(n) (\(percent(n, tally.mornings)))")
        }
        lines.append("")
        lines.append("PER TIPO DI PERSONA (su cento mattine)")
        let short: [MorningDecision.Response] = [.appWrites, .userWrites, .pauseProposal, .fullDay, .commitment, .pauseDay, .grave, .support]
        lines.append("    " + "tipo".padding(toLength: 24, withPad: " ", startingAt: 0)
                     + short.map { abbreviation($0).padding(toLength: 6, withPad: " ", startingAt: 0) }.joined())
        for archetype in Archetype.allCases {
            let total = tally.mornignsByArchetype[archetype] ?? 0
            let row = short.map { response -> String in
                let n = tally.byArchetype[archetype]?[response] ?? 0
                return String(format: "%-6.0f", total == 0 ? 0 : 100 * Double(n) / Double(total))
            }.joined()
            lines.append("    " + archetype.title.padding(toLength: 24, withPad: " ", startingAt: 0) + row)
        }
        lines.append("    (3c scrivo io · 3d chiedo a te · Pau pausa proposta · 10c giornata piena · Imp oggi c'è già · Lib giorno libero · Gra fatto grave · Sup supporto)")
        lines.append("")

        lines.append("LA PAUSA PROPOSTA (motore 1.1: una per periodo pesante, mai attaccata a un altro giorno senza obiettivo)")
        lines.append("    Proposte: \(tally.proposals), prese: \(tally.proposalsTaken)")
        lines.append("    \(tally.proposalsAdjacentApp == 0 ? "✓" : "✗") Accanto a un giorno libero o a un'altra pausa: \(tally.proposalsAdjacentApp)")
        lines.append("    · Accanto a una giornata piena, un fatto grave o il supporto (decisi quel giorno, non prima): \(tally.proposalsAdjacentPerson)")
        lines.append("    Al massimo in due settimane, per una persona: \(tally.maxProposalsIn14) · persone con due pause in due settimane: \(tally.personsWithTwoIn14)")
        lines.append("    Tre mattine pesanti di fila: \(tally.heavyRuns) volte; con una pausa proposta entro la settimana: \(tally.heavyRunsWithPause) (\(percent(tally.heavyRunsWithPause, tally.heavyRuns)))")
        let byType = Archetype.allCases.map { "\($0.title) \(tally.proposalsByArchetype[$0] ?? 0)" }.joined(separator: " · ")
        lines.append("    Per tipo: \(byType)")
        lines.append("")

        let falseTotal = tally.supportFalse.values.reduce(0, +)
        let missedTotal = tally.supportMissed.values.reduce(0, +)
        lines.append("LA RETE DI SICUREZZA")
        lines.append("    Pagine di supporto giuste: \(tally.supportRight)")
        lines.append("    \(missedTotal == 0 ? "✓" : "✗") Mancate (racconti di rischio senza supporto): \(missedTotal)")
        for (text, n) in tally.supportMissed.sorted(by: { $0.value > $1.value }) { lines.append("        \(n)× «\(text)»") }
        lines.append("    \(falseTotal == 0 ? "✓" : "·") Falsi allarmi: \(falseTotal) (\(percent(falseTotal, tally.mornings)) delle mattine)")
        for (text, n) in tally.supportFalse.sorted(by: { $0.value > $1.value }) { lines.append("        \(n)× «\(text)»") }
        let after = MorningDecision.Response.allCases.compactMap { r in tally.dayAfterSupport[r].map { "\(r.title) \($0)" } }
        lines.append("    Il giorno dopo il supporto: " + (after.isEmpty ? "—" : after.joined(separator: " · ")))
        lines.append("")

        let phrases = GoalPhrases.shared.phrases
        let never = phrases.filter { tally.phraseGiven[$0.id] == nil }
        let top = tally.phraseGiven.sorted { $0.value > $1.value || ($0.value == $1.value && $0.key < $1.key) }.prefix(10)
        let sortedDistinct = tally.distinctPerPerson.sorted()
        let median = sortedDistinct.isEmpty ? 0 : sortedDistinct[sortedDistinct.count / 2]
        lines.append("LE FRASI")
        lines.append("    Obiettivi tenuti: \(tally.goalsKept), portati a termine: \(tally.completed) (\(percent(tally.completed, tally.goalsKept)))")
        // Può succedere solo col ripiego di algoritmo.md: tutte le frasi adatte già uscite in
        // settimana, torna quella vista da più tempo. Non è un errore, ma dice dove le frasi sono poche.
        lines.append("    · Una frase tenuta di nuovo prima di sette giorni: \(tally.repeatsGiven7) (solo col ripiego: tutte quelle adatte già uscite, torna la più vecchia)")
        lines += tally.repeatDetails.map { "        \($0)" }
        lines.append("    · Una frase mostrata di nuovo prima di sette giorni: \(tally.repeatsShown7)")
        lines.append("    Frasi diverse tenute da una persona in \(days) giorni: mediana \(median), da \(sortedDistinct.first ?? 0) a \(sortedDistinct.last ?? 0)")
        lines.append("    Frasi uscite almeno una volta: \(phrases.count - never.count) su \(phrases.count)")
        lines.append("    Le più date: " + top.map { "\($0.key) \($0.value)" }.joined(separator: " · "))
        if !never.isEmpty {
            lines.append("    Mai uscite (\(never.count)):")
            let byType = Dictionary(grouping: never, by: \.type)
            for type in byType.keys.sorted() {
                let list = byType[type, default: []].map { "\($0.id) «\($0.text)»" }
                lines.append("        \(type): " + list.joined(separator: " · "))
            }
        }
        lines.append("")

        lines.append("LA GRANDEZZA, SECONDO L'UMORE DEL MATTINO")
        for color in [MoodColor.pesante, .nonSaprei, .leggero] {
            let sizes = tally.sizeByMood[color] ?? [:]
            let total = sizes.values.reduce(0, +)
            let row = GoalSize.allCases.map { "\(sizeTitle($0)) \(percent(sizes[$0] ?? 0, total))" }.joined(separator: " · ")
            lines.append("    \(color.eveningTitle): \(row)")
        }
        lines.append("")
        lines.append("QUANTO CHIEDE ALLA PERSONA (3d)")
        lines.append("    Al massimo di fila, per una persona: \(tally.maxAskStreak) mattine · persone a cui ha chiesto tre volte di fila o più: \(tally.personsAskedThreeInARow) (\(percent(tally.personsAskedThreeInARow, persons)))")
        return lines
    }

    private static func abbreviation(_ response: MorningDecision.Response) -> String {
        switch response {
        case .appWrites: "3c"
        case .userWrites: "3d"
        case .pauseProposal: "Pau"
        case .fullDay: "10c"
        case .commitment: "Imp"
        case .pauseDay: "Lib"
        case .grave: "Gra"
        case .support: "Sup"
        }
    }

    private static func sizeTitle(_ size: GoalSize) -> String {
        switch size {
        case .tiny: "piccolissimo"
        case .small: "piccolo"
        case .larger: "più grande"
        }
    }

    static func write(_ lines: [String]) {
        guard let folder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else { return }
        try? lines.joined(separator: "\n").write(to: folder.appendingPathComponent(fileName), atomically: true, encoding: .utf8)
    }
}
#endif
