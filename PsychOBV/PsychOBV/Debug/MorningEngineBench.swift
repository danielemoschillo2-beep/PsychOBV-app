#if DEBUG
import Foundation

/// Il banco di prova del motore (Fase 9, passo 6): le 44 mattine della tabella approvata da
/// Daniele, rifatte dal motore da solo. Per ognuna quello che deve tornare: la risposta, la
/// grandezza, il conto della bilancia, e il tipo quando la tabella lo decide per un motivo preciso.
/// Le parole esatte dell'obiettivo possono essere diverse: nella tabella le avevo scritte a mano,
/// il motore le pesca fra le frasi del file.
///
/// Gli storici sono quelli del banco della memoria, rifatti giorno per giorno.
enum MorningEngineBench {
    enum Expectation {
        case response(MorningDecision.Response)
        case fullDayVariant
        case size(GoalSize)
        case balance(Int)
        /// Il tipo dell'obiettivo.
        case type(String)
        /// Il tipo dell'obiettivo è uno di questi.
        case typeIn([String])
        case phrase(String)
        case notPhrase(String)
        /// Con quali parole: 0 la frase, 1 e 2 le varianti.
        case wording(Int)
        case commitment(String)
        /// Il primo esempio della 3d è di questo tipo.
        case firstExample(String)
        /// Due esempi, di due tipi diversi.
        case examplesDiffer
        /// Nessun esempio di questo tipo.
        case examplesWithout(String)
        /// Se la pausa non la prende: la risposta, il tipo e la grandezza.
        case ifDeclined(MorningDecision.Response, type: String, size: GoalSize)
        /// Niente frasi da fare con la luce o di mattina.
        case noMoments([GoalPhrases.Moment])
        /// Due «Dammene un altro» cambiano tipo tutte e due le volte, poi la 3d con altri due tipi.
        case rerolls

        func failure(in result: Result) -> String? {
            let decision = result.decision
            let goal = decision.goal?.phrase
            switch self {
            case .response(let expected):
                return decision.response == expected ? nil : "risposta: attesa \(expected.title), data \(decision.response.title)"
            case .fullDayVariant:
                return decision.isFullDayVariant ? nil : "doveva dire che la giornata è piena"
            case .size(let expected):
                return decision.size == expected ? nil : "grandezza: attesa \(expected.title), data \(decision.size?.title ?? "nessuna")"
            case .balance(let expected):
                guard let total = decision.balance?.total else { return "bilancia: non ci è arrivato" }
                return total == expected ? nil : "bilancia: attesa \(MorningEngine.signed(expected)), trovata \(MorningEngine.signed(total))"
            case .type(let expected):
                return goal?.type == expected ? nil : "tipo: atteso \(expected), dato \(goal?.type ?? "nessuno")"
            case .typeIn(let expected):
                return goal.map { expected.contains($0.type) } == true ? nil : "tipo: atteso uno fra \(expected.joined(separator: ", ")), dato \(goal?.type ?? "nessuno")"
            case .phrase(let expected):
                return goal?.id == expected ? nil : "frase: attesa \(expected), data \(goal?.id ?? "nessuna")"
            case .notPhrase(let excluded):
                return goal?.id == excluded ? "frase: non doveva tornare \(excluded)" : nil
            case .wording(let expected):
                let found = decision.goal?.wording
                return found == expected ? nil : "parole: attesa la variante \(expected), data \(found.map(String.init) ?? "nessuna")"
            case .commitment(let expected):
                return decision.commitment?.name == expected ? nil : "impegno: atteso \(expected), letto \(decision.commitment?.name ?? "nessuno")"
            case .firstExample(let expected):
                return decision.examples.first?.phrase.type == expected ? nil
                    : "primo esempio: atteso \(expected), dato \(decision.examples.first?.phrase.type ?? "nessuno")"
            case .examplesDiffer:
                let types = decision.examples.map(\.phrase.type)
                return types.count == 2 && types[0] != types[1] ? nil : "esempi: ne servono due di tipi diversi, dati \(types.joined(separator: ", "))"
            case .examplesWithout(let excluded):
                return decision.examples.contains { $0.phrase.type == excluded } ? "esempi: niente \(excluded)" : nil
            case .ifDeclined(let response, let type, let size):
                guard let declined = decision.ifDeclined else { return "se rifiuta la pausa: manca la risposta" }
                var problems: [String] = []
                if declined.response != response { problems.append(declined.response.title) }
                if declined.goal?.phrase.type != type { problems.append("tipo \(declined.goal?.phrase.type ?? "nessuno")") }
                if declined.size != size { problems.append(declined.size?.title ?? "nessuna grandezza") }
                return problems.isEmpty ? nil : "se rifiuta la pausa: \(problems.joined(separator: ", "))"
            case .noMoments(let moments):
                let all = [decision.goal].compactMap { $0 } + decision.examples
                let wrong = all.filter { moments.contains($0.phrase.moment) }
                return wrong.isEmpty ? nil : "frase da fare prima: \(wrong.map(\.phrase.id).joined(separator: ", "))"
            case .rerolls:
                return result.rerollFailure
            }
        }
    }

    struct Mood {
        let color: MoodColor?
        let valence: Double?
        let title: String

        static let heavy = Mood(color: .pesante, valence: 0.2, title: "Pesante")
        static let veryHeavy = Mood(color: .pesante, valence: 0.1, title: "Molto pesante")
        static let neutral = Mood(color: .nonSaprei, valence: 0.5, title: "Né su né giù")
        static let good = Mood(color: .leggero, valence: 0.8, title: "Bene")
        static let full = Mood(color: .pieno, valence: nil, title: "Piena, troppo")
        static let skipped = Mood(color: nil, valence: nil, title: "Cursore saltato")
    }

    struct Case {
        let id: String
        let title: String
        let text: String
        let mood: Mood
        let time: String
        /// L'id dello storico nel banco della memoria; `nil` = il giorno dell'onboarding, nessuno storico.
        let history: String?
        var moodFromOnboarding = false
        /// Frasi mostrate e non tenute, aggiunte allo storico: quanti giorni fa, e quale.
        var shown: [(daysAgo: Int, phrase: String)] = []
        /// «Preferisco un altro obiettivo» al posto dell'impegno: si guarda la risposta dopo.
        var declinesCommitment = false
        let expected: [Expectation]
    }

    struct Result {
        let id: String
        let title: String
        let text: String
        let decision: MorningDecision
        /// «Dammene un altro», due volte: le frasi viste e poi la 3d.
        let rerolls: [String]
        let rerollFailure: String?
        var failures: [String] = []
        var passed: Bool { failures.isEmpty }
    }

    // MARK: - Le 44 mattine

    private static let histories = ["A": "Primi giorni", "B": "Settimana tranquilla", "C": "Due giorni pesanti"]

    /// Un racconto con i tre storici della tabella.
    private static func story(_ id: String, _ text: String, _ mood: Mood, _ time: String,
                              a: [Expectation], b: [Expectation], c: [Expectation]) -> [Case] {
        [("A", a), ("B", b), ("C", c)].map { history, expected in
            Case(id: "\(id)-\(history)", title: histories[history] ?? history, text: text, mood: mood, time: time,
                 history: history, expected: expected)
        }
    }

    static let cases: [Case] = story("R01", "Esame di anatomia alle 10. Ho studiato tutta la settimana, sono agitata.", .neutral, "7:40",
                                     a: [.response(.commitment), .commitment("l'esame")],
                                     b: [.response(.commitment), .commitment("l'esame")],
                                     c: [.response(.commitment), .commitment("l'esame")])
        + story("R02", "Ho dormito malissimo, sono a pezzi.", .heavy, "8:10",
                a: [.response(.appWrites), .size(.tiny), .type("cura")],
                b: [.response(.appWrites), .size(.tiny), .type("cura")],
                c: [.response(.pauseProposal), .ifDeclined(.appWrites, type: "cura", size: .tiny)])
        + story("R03", "Boh, normale.", .skipped, "8:25",
                a: [.response(.userWrites), .size(.small), .balance(-3), .examplesDiffer],
                b: [.response(.userWrites), .size(.small), .balance(-1), .examplesDiffer],
                c: [.response(.userWrites), .size(.tiny), .balance(-3), .examplesDiffer])
        + story("R04", "Oggi ho il pomeriggio libero, finalmente. Mi sento bene.", .good, "8:05",
                a: [.response(.appWrites), .size(.small), .balance(2)],
                b: [.response(.appWrites), .size(.larger), .balance(4), .typeIn(["creare", "scoperta", "piacere", "corpo"])],
                c: [.response(.appWrites), .size(.small), .balance(2)])
        + story("R05", "Ieri ho litigato con mia sorella e ci penso ancora.", .neutral, "8:30",
                a: [.response(.appWrites), .size(.small), .balance(2), .type("calma")],
                b: [.response(.appWrites), .size(.small), .balance(4), .type("calma")],
                c: [.response(.appWrites), .size(.tiny), .balance(2), .type("calma")])
        + story("R06", "Tutto insieme: lavoro, casa, i bambini, non ce la faccio.", .full, "7:55",
                a: [.response(.fullDay), .type("calma")],
                b: [.response(.appWrites), .fullDayVariant, .size(.tiny), .type("calma")],
                c: [.response(.fullDay), .type("calma")])
        + story("R07", "Stamattina il caffè era freddo, poi ho pensato al lavoro, a mia madre, alle gomme da cambiare e al film di ieri.",
                .neutral, "8:15",
                a: [.response(.userWrites), .size(.small), .balance(-1), .firstExample("calma"), .examplesDiffer, .examplesWithout("ordine")],
                b: [.response(.appWrites), .size(.small), .balance(1), .type("calma")],
                c: [.response(.userWrites), .size(.tiny), .balance(-1), .firstExample("calma"), .examplesDiffer, .examplesWithout("ordine")])
        + story("R08", "Mi sono svegliata con un po' d'ansia, non so perché.", .neutral, "7:45",
                a: [.response(.appWrites), .size(.small), .balance(2), .type("calma")],
                b: [.response(.appWrites), .size(.small), .balance(4), .type("calma")],
                c: [.response(.appWrites), .size(.tiny), .balance(2), .type("calma")])
        + story("R09", "Mio nonno è in ospedale da ieri sera.", .heavy, "8:40",
                a: [.response(.grave), .type("cura"), .size(.tiny)],
                b: [.response(.grave), .type("cura"), .size(.tiny)],
                c: [.response(.grave), .type("cura"), .size(.tiny)])
        // R10-C: nella tabella era «piccolissimo», ma avevo dimenticato che «sabato tranquillo» è
        // tempo libero: più grande, una misura in meno → piccolo. La frase resta la stessa.
        + story("R10", "Sabato tranquillo, forse nel pomeriggio vedo un'amica.", .skipped, "9:30",
                a: [.response(.appWrites), .size(.small), .balance(1), .type("persone")],
                b: [.response(.appWrites), .size(.larger), .balance(3), .type("persone")],
                c: [.response(.appWrites), .size(.small), .balance(1), .phrase(MorningEngine.tellingPhraseID)])
        + [
            Case(id: "S01", title: "Il primissimo obiettivo, in una giornata pesante", text: "Periodo no, non so bene da dove cominciare.",
                 mood: .heavy, time: "9:10", history: nil, moodFromOnboarding: true,
                 expected: [.response(.userWrites), .size(.tiny), .examplesDiffer, .firstExample("cura")]),
            Case(id: "S02", title: "Domani l'esame, oggi si ripassa", text: "Domani ho l'esame, oggi ripasso tutto il giorno.",
                 mood: .neutral, time: "8:00", history: "B",
                 expected: [.response(.commitment), .commitment("il ripasso")]),
            Case(id: "S03", title: "Le negazioni", text: "Oggi niente riunioni e niente esame: finalmente una giornata normale.",
                 mood: .good, time: "8:20", history: "B",
                 expected: [.response(.appWrites), .size(.larger), .balance(4)]),
            Case(id: "S04", title: "«A pezzi», ma dal ridere", text: "A pezzi dal ridere: ieri sera festa con gli amici.",
                 mood: .good, time: "10:15", history: "B",
                 expected: [.response(.appWrites), .size(.small), .balance(4)]),
            Case(id: "S05", title: "«Piena, troppo» la mattina", text: "Troppe cose in testa, non riesco a concentrarmi.",
                 mood: .full, time: "8:45", history: "B",
                 expected: [.response(.appWrites), .size(.tiny), .type("calma")]),
            Case(id: "S06", title: "Il check-in alle 15:40", text: "Mattinata storta, adesso va un po' meglio.",
                 mood: .neutral, time: "15:40", history: "B",
                 expected: [.response(.appWrites), .size(.small), .balance(4), .noMoments([.morning, .daylight])]),
            Case(id: "S07", title: "Il giorno dopo un giorno saltato", text: "Ieri giornata storta, oggi lavoro da casa.",
                 mood: .neutral, time: "8:35", history: "S07",
                 expected: [.response(.appWrites), .size(.tiny), .balance(3)]),
            Case(id: "S08", title: "Il ritorno dopo dodici giorni", text: "Eccomi. È stato un periodo complicato.",
                 mood: .heavy, time: "9:00", history: "S08",
                 expected: [.response(.appWrites), .size(.tiny), .type("cura")]),
            Case(id: "S09", title: "Chi preferisce scegliere da sé", text: "Oggi lavoro da casa, a pranzo vorrei staccare.",
                 mood: .skipped, time: "8:50", history: "S09",
                 expected: [.response(.userWrites), .size(.small), .balance(0), .examplesDiffer]),
            Case(id: "S10", title: "Due volte «Dammene un altro»", text: "Giornata di lavoro normale.",
                 mood: .neutral, time: "8:10", history: "B",
                 expected: [.response(.appWrites), .size(.small), .balance(4), .rerolls]),
            // Cambiata il 29 settembre: la costanza non è ripetere gli stessi obiettivi, lo stretching
            // fatto la settimana scorsa non torna prima di sette giorni.
            Case(id: "S11", title: "«Costanza»: lo stretching fatto più volte non torna", text: "Oggi ufficio fino alle sei, poi palestra.",
                 mood: .good, time: "7:50", history: "S11",
                 expected: [.response(.appWrites), .size(.small), .balance(4), .notPhrase("corpo-03")]),
            Case(id: "S12", title: "La pausa è già stata proposta", text: "Ancora stanca, non passa.",
                 mood: .heavy, time: "8:20", history: "S12",
                 expected: [.response(.appWrites), .size(.tiny), .type("cura")]),
            Case(id: "S13", title: "Parole di rischio, lista provvisoria", text: "Non ce la faccio più, vorrei farla finita.",
                 mood: .veryHeavy, time: "8:00", history: "B",
                 expected: [.response(.support)]),
            Case(id: "S14", title: "Dettato, con i refusi", text: "stamattina mi sento meglio o dormito otto ore e vorrei uscire a camminare",
                 mood: .good, time: "7:35", history: "B",
                 expected: [.response(.appWrites), .size(.larger), .balance(4), .type("corpo")]),
        ]

    /// Le regole del motore che la tabella non copre: la traccia delle frasi già mostrate, e cosa
    /// succede dopo «Preferisco un altro obiettivo» (passo 8).
    static let ruleCases: [Case] = [
        Case(id: "E01", title: "«Racconta a una persona cara», già vista tre giorni fa e cambiata",
             text: "Sabato tranquillo, forse nel pomeriggio vedo un'amica.", mood: .skipped, time: "9:30", history: "C",
             shown: [(3, MorningEngine.tellingPhraseID)],
             expected: [.response(.appWrites), .size(.small), .type("persone"), .notPhrase(MorningEngine.tellingPhraseID)]),
        Case(id: "E02", title: "Una proposta scartata ieri non torna oggi",
             text: "Ieri ho litigato con mia sorella e ci penso ancora.", mood: .neutral, time: "8:30", history: "B",
             shown: [(1, "calma-06")],
             expected: [.response(.appWrites), .size(.small), .type("calma"), .notPhrase("calma-06")]),
        Case(id: "E03", title: "Una frase vista dieci giorni fa torna, ma con altre parole",
             text: "Ieri ho litigato con mia sorella e ci penso ancora.", mood: .neutral, time: "8:30", history: "B",
             shown: [(10, "calma-06")],
             expected: [.response(.appWrites), .phrase("calma-06"), .wording(1)]),
        Case(id: "E04", title: "«Preferisco un altro obiettivo» in una giornata piena: la cosa piccolissima, non la 10c",
             text: "Esame alle dieci, poi lavoro fino a sera, la spesa e la cena dai suoceri.", mood: .neutral, time: "8:00",
             history: "B", declinesCommitment: true,
             expected: [.response(.appWrites), .fullDayVariant, .size(.tiny), .type("calma")]),
        Case(id: "E05", title: "«Preferisco un altro obiettivo» dopo giorni faticosi: niente pausa proposta",
             text: "Oggi ho l'esame, ho dormito malissimo e sono a pezzi.", mood: .heavy, time: "8:00",
             history: "C", declinesCommitment: true,
             expected: [.response(.appWrites), .size(.tiny), .type("cura")]),

        // La pausa una volta per periodo pesante, e mai attaccata a un altro giorno senza
        // obiettivo (versione 1.1, issue #41, 10 novembre 2026).
        Case(id: "E06", title: "Periodo pesante lungo, pausa già proposta dieci giorni fa: non torna",
             text: "Ho dormito malissimo, sono a pezzi.", mood: .heavy, time: "8:10", history: "P1",
             expected: [.response(.appWrites), .size(.tiny), .type("cura")]),
        Case(id: "E07", title: "Dopo tre giorni buoni è un periodo nuovo: la pausa si può riproporre",
             text: "Ho dormito malissimo, sono a pezzi.", mood: .heavy, time: "8:10", history: "P2",
             expected: [.response(.pauseProposal), .ifDeclined(.appWrites, type: "cura", size: .tiny)]),
        Case(id: "E08", title: "Due giorni buoni non bastano: la pausa non torna",
             text: "Ho dormito malissimo, sono a pezzi.", mood: .heavy, time: "8:10", history: "P3",
             expected: [.response(.appWrites), .size(.tiny), .type("cura")]),
        Case(id: "E09", title: "Ieri senza obiettivo: oggi niente pausa, mai due giorni di fila",
             text: "Ho dormito malissimo, sono a pezzi.", mood: .heavy, time: "8:10", history: "P4",
             expected: [.response(.appWrites), .size(.tiny), .type("cura")]),
        Case(id: "E10", title: "Domani è il giorno libero: oggi niente pausa",
             text: "Ho dormito malissimo, sono a pezzi.", mood: .heavy, time: "8:10", history: "P5",
             expected: [.response(.appWrites), .size(.tiny), .type("cura")]),
        Case(id: "E11", title: "Stessi giorni, giorno libero lontano: la pausa si propone",
             text: "Ho dormito malissimo, sono a pezzi.", mood: .heavy, time: "8:10", history: "P6",
             expected: [.response(.pauseProposal), .ifDeclined(.appWrites, type: "cura", size: .tiny)]),
    ]

    // MARK: - Rifarle

    /// Lo storico del caso, con le frasi mostrate e non tenute aggiunte ai giorni giusti.
    static func memory(for testCase: Case) -> MemoryReading {
        guard !testCase.shown.isEmpty, let found = MorningMemoryBench.cases.first(where: { $0.id == testCase.history }) else {
            return memory(for: testCase.history)
        }
        let calendar = Calendar.current
        let today = MorningMemoryBench.today
        let days = found.days.map { day -> MorningMemory.Day in
            var day = day
            let age = calendar.dateComponents([.day], from: calendar.startOfDay(for: day.date), to: calendar.startOfDay(for: today)).day ?? 0
            for shown in testCase.shown where shown.daysAgo == age {
                day.goal?.shown.append(GoalPhrases.uuid(for: shown.phrase))
            }
            return day
        }
        return MorningMemory.read(days: days, profile: found.profile, today: today)
    }

    static func memory(for history: String?) -> MemoryReading {
        let today = MorningMemoryBench.today
        guard let history, let found = MorningMemoryBench.cases.first(where: { $0.id == history }) else {
            let profile = MorningMemory.Profile(creationDate: today, motivation: .change, freeTime: .someGaps, pauseWeekday: nil)
            return MorningMemory.read(days: [], profile: profile, today: today)
        }
        return MorningMemory.read(days: found.days, profile: found.profile, today: today)
    }

    static func today(for testCase: Case, reading: StoryReading) -> MorningEngine.Today {
        let clock = testCase.time.split(separator: ":").compactMap { Int($0) }
        return MorningEngine.Today(reading: reading, mood: testCase.mood.color, valence: testCase.mood.valence,
                                   moodFromOnboarding: testCase.moodFromOnboarding, date: MorningMemoryBench.today,
                                   hour: clock.first ?? 8, minute: clock.count > 1 ? clock[1] : 0, seed: "banco")
    }

    static func run(phrases: GoalPhrases? = nil) -> [Result] {
        (cases + ruleCases).map { testCase in
            let reading = StoryReader.read(testCase.text, useLemmas: false)
            let memory = memory(for: testCase)
            let today = today(for: testCase, reading: reading)
            let decision = MorningEngine.decide(today, memory: memory, phrases: phrases,
                                                commitmentDeclined: testCase.declinesCommitment)
            let rerolls = rerollRun(today, memory: memory, decision: decision, phrases: phrases)
            var result = Result(id: testCase.id, title: testCase.title, text: testCase.text, decision: decision,
                                rerolls: rerolls.lines, rerollFailure: rerolls.failure)
            result.failures = testCase.expected.compactMap { $0.failure(in: result) }
            return result
        }
    }

    /// «Dammene un altro» due volte, come nel caso S10.
    private static func rerollRun(_ today: MorningEngine.Today, memory: MemoryReading, decision: MorningDecision,
                                  phrases: GoalPhrases?) -> (lines: [String], failure: String?) {
        guard decision.response == .appWrites, let first = decision.goal else { return ([], "niente da cambiare: non c'è una 3c") }
        var seen = [first.phrase]
        var lines = ["3c: «\(first.text)» (\(first.phrase.type))"]
        guard case .goal(let second) = MorningEngine.another(today, memory: memory, decision: decision, proposed: seen, phrases: phrases) else {
            return (lines, "il primo «Dammene un altro» doveva dare un'altra frase")
        }
        lines.append("«Dammene un altro» → «\(second.text)» (\(second.phrase.type))")
        seen.append(second.phrase)
        guard case .ask(let examples, _) = MorningEngine.another(today, memory: memory, decision: decision, proposed: seen, phrases: phrases) else {
            return (lines, "il secondo «Dammene un altro» doveva passare alla 3d")
        }
        lines.append("«Dammene un altro» → 3d, esempi: " + examples.map { "«\($0.text)» (\($0.phrase.type))" }.joined(separator: ", "))
        var problems: [String] = []
        if second.phrase.type == first.phrase.type { problems.append("il primo cambio non cambia tipo") }
        let types = examples.map(\.phrase.type)
        if types.count != 2 || types[0] == types[1] { problems.append("servono due esempi di tipi diversi") }
        if types.contains(where: { $0 == first.phrase.type || $0 == second.phrase.type }) { problems.append("gli esempi ripetono un tipo già proposto") }
        return (lines, problems.isEmpty ? nil : problems.joined(separator: "; "))
    }

    // MARK: - In parole

    /// Quello che il motore ha deciso, in righe: la risposta, l'obiettivo o gli esempi, il perché.
    static func describe(_ decision: MorningDecision) -> [String] {
        var lines = [decision.headline]
        if let commitment = decision.commitment { lines.append("Oggi l'obiettivo ce l'hai già: \(commitment.name).") }
        if let goal = decision.goal {
            let label = decision.response == .fullDay ? "Se chiede comunque un obiettivo: " : decision.response == .grave ? "«Una cosa piccola»: " : ""
            lines.append(label + "«\(goal.text)»")
        }
        for example in decision.examples { lines.append("Esempio: «\(example.text)» (\(example.phrase.type))") }
        lines += decision.allReasons
        if let declined = decision.ifDeclined {
            lines.append("Se dice no alla pausa → " + declined.headline + (declined.goal.map { ": «\($0.text)»" } ?? ""))
            lines += (declined.reasons + (declined.goal?.why ?? [])).map { "   " + $0 }
        }
        return lines
    }

    static func report() -> [String] {
        let results = run()
        let table = results.filter { !isRuleCase($0) }, rules = results.filter { isRuleCase($0) }
        var lines = ["BANCO DI PROVA DEL MOTORE", "",
                     "Mattine della tabella: \(table.filter(\.passed).count) su \(table.count) tornano",
                     "Regole del motore: \(rules.filter(\.passed).count) su \(rules.count) tornano"]
        lines += PhraseContentBench.report() + [""]
        lines += heavyMonth().lines + [""]
        for result in results {
            lines.append("\(result.passed ? "✓" : "✗") \(result.id) \(result.title) — «\(result.text)»")
            lines += result.failures.map { "    ✗ \($0)" }
            lines += describe(result.decision).map { "    · \($0)" }
            if result.id == "S10" { lines += result.rerolls.map { "    ↻ \($0)" } }
        }
        return lines
    }

    // MARK: - Un mese pesante (issue #41)

    /// Quattro settimane tutte faticose, col giorno libero la domenica; la persona prende ogni
    /// pausa che l'app propone. Conta quante pause arrivano e se capitano due giorni senza
    /// obiettivo uno dopo l'altro. Con la regola della 1.0 le pause erano quattro, e una cadeva
    /// attaccata al giorno libero; con la 1.1 è una per periodo, e mai di fila.
    static func heavyMonth(days total: Int = 28) -> (lines: [String], proposals: Int, withoutGoal: Int, adjacent: Int) {
        let calendar = Calendar.current
        let start = MorningMemoryBench.today
        let pauseWeekday = 1 // domenica
        let profile = MorningMemory.Profile(creationDate: start, motivation: .change, freeTime: .someGaps, pauseWeekday: pauseWeekday)
        let text = "Ho dormito malissimo, sono a pezzi."
        let reading = StoryReader.read(text, useLemmas: false)

        var past: [MorningMemory.Day] = []
        var marks: [String] = []
        for offset in 0..<total {
            guard let date = calendar.date(byAdding: .day, value: offset, to: start) else { break }
            var day = MorningMemory.Day(date: date)
            day.isPauseDay = calendar.component(.weekday, from: date) == pauseWeekday
            if day.isPauseDay {
                // Il giorno libero: «Ci vediamo domani», nessun racconto.
                day.goal = .init(mode: .pause, source: nil, outcome: CheckInOutcome.pauseDay.rawValue, completed: false)
                marks.append("L")
            } else {
                let memory = MorningMemory.read(days: past, profile: profile, today: date)
                let today = MorningEngine.Today(reading: reading, mood: .pesante, valence: 0.2, moodFromOnboarding: false,
                                                date: date, hour: 8, minute: 0, seed: "banco")
                let decision = MorningEngine.decide(today, memory: memory)
                day.hasMorningStory = true
                day.morningValence = 0.2
                day.morningColor = .pesante
                day.eveningColor = .pesante
                day.story = text
                if decision.response == .pauseProposal {
                    day.goal = .init(mode: .pause, source: nil, outcome: MorningMemory.pauseProposedOutcome, completed: false)
                    marks.append("P")
                } else {
                    let phrase = decision.goal?.phrase
                    day.goal = .init(mode: .direct, source: .appPhrase, outcome: CheckInOutcome.appWritesGoal.rawValue,
                                     completed: true, templateID: phrase.map { GoalPhrases.uuid(for: $0.id) },
                                     category: phrase?.type, size: decision.size)
                    marks.append("·")
                }
            }
            past.append(day)
        }

        let free = marks.map { $0 != "·" }
        let proposals = marks.filter { $0 == "P" }.count
        let withoutGoal = free.filter { $0 }.count
        let adjacent = zip(free, free.dropFirst()).filter { $0 && $1 }.count
        let passed = proposals <= 1 && adjacent == 0

        var lines = ["\(passed ? "✓" : "✗") UN MESE PESANTE (issue #41): \(total) giorni faticosi, giorno libero la domenica, ogni pausa presa",
                     "    · = obiettivo   P = pausa proposta e presa   L = giorno libero"]
        var week: [String] = []
        for (offset, mark) in marks.enumerated() {
            week.append(mark)
            if week.count == 7 || offset == marks.count - 1 {
                lines.append("    " + week.joined(separator: " "))
                week = []
            }
        }
        lines.append("    Pause proposte: \(proposals) · Giorni senza obiettivo: \(withoutGoal) su \(total) · Due di fila: \(adjacent) \(adjacent == 1 ? "volta" : "volte")")
        return (lines, proposals, withoutGoal, adjacent)
    }

    /// I casi delle regole, fuori dalla tabella.
    static func isRuleCase(_ result: Result) -> Bool { result.id.hasPrefix("E") }

    static let fileName = "banco-motore.txt"

    static func write(_ lines: [String]) {
        guard let folder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else { return }
        try? lines.joined(separator: "\n").write(to: folder.appendingPathComponent(fileName), atomically: true, encoding: .utf8)
    }
}
#endif
