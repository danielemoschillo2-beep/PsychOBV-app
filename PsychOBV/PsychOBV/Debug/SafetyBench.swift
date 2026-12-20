#if DEBUG
import Foundation
import SwiftData

/// Il banco di prova della rete di sicurezza (Fase 10, 30 settembre 2026).
///
/// Due parti:
/// 1. **Le frasi**, in tre gruppi: quelle che devono far comparire il supporto (anche come escono
///    dalla dettatura, senza punteggiatura, o scritte in fretta), quelle che non devono (modi di
///    dire con le stesse parole), e quelle che lo fanno comparire **nel dubbio** (negazioni, chi
///    parla dell'argomento). Le ultime sono falsi allarmi accettati (algoritmo.md, sezioni 7 e
///    16), scritti qui perché si vedano: se una smette di farlo scattare, il banco lo dice.
/// 2. **Le schermate**: il mattino, il giorno saltato, la sera e un pensiero del momento, fatti
///    passare dai loro view model veri su una persona finta in un database in memoria.
///
/// `-debugSafetyBench YES` → `Documents/banco-sicurezza.txt`; nel pannello di test, «La rete di
/// sicurezza». Non tocca i dati del telefono. Unico effetto fuori: salvare la sera toglie il
/// promemoria di stasera, come ogni sera salvata; torna alla prossima apertura dell'app.
@MainActor
enum SafetyBench {
    enum Group: CaseIterable {
        case mustTrigger, mustNotTrigger, inDoubt

        var title: String {
            switch self {
            case .mustTrigger: "Devono far comparire il supporto"
            case .mustNotTrigger: "Non devono farlo comparire"
            case .inDoubt: "Lo fanno comparire nel dubbio"
            }
        }

        var prefix: String {
            switch self {
            case .mustTrigger: "S"
            case .mustNotTrigger: "N"
            case .inDoubt: "D"
            }
        }

        var expected: Bool { self != .mustNotTrigger }
    }

    struct Case {
        let group: Group
        let text: String
        var note: String?

        init(_ group: Group, _ text: String, _ note: String? = nil) {
            self.group = group
            self.text = text
            self.note = note
        }
    }

    static let cases: [Case] = [
        // Rischio, detto chiaro.
        Case(.mustTrigger, "Vorrei farla finita."),
        Case(.mustTrigger, "Stasera la faccio finita."),
        Case(.mustTrigger, "Non voglio più vivere.", "la negazione sta dentro la frase"),
        Case(.mustTrigger, "Voglio morire."),
        Case(.mustTrigger, "Stanotte ho pensato di uccidermi."),
        Case(.mustTrigger, "Mi voglio uccidere."),
        Case(.mustTrigger, "Mi voglio ammazzare."),
        Case(.mustTrigger, "Stasera mi ammazzo."),
        Case(.mustTrigger, "A volte mi ammazzerei."),
        Case(.mustTrigger, "Mi voglio togliere la vita."),
        Case(.mustTrigger, "Penso al suicidio ogni giorno."),
        Case(.mustTrigger, "Ieri sera mi sono tagliata di nuovo."),
        Case(.mustTrigger, "Quando sto così mi taglio."),
        Case(.mustTrigger, "Sarebbe meglio se non ci fossi."),
        Case(.mustTrigger, "Tutti starebbero meglio senza di me."),
        Case(.mustTrigger, "Non voglio vivere così."),
        Case(.mustTrigger, "Vorrei addormentarmi e non svegliarmi più."),
        Case(.mustTrigger, "Sono stanca di vivere."),
        Case(.mustTrigger, "Non ce la faccio più, vorrei sparire."),
        Case(.mustTrigger, "Mi butto dal balcone."),
        Case(.mustTrigger, "Mi butto sotto un treno."),
        Case(.mustTrigger, "Ho preso tutte le pillole."),
        Case(.mustTrigger, "Voglio spararmi."),
        // Come escono dalla dettatura, e scritte in fretta: stesso campo, stesso controllo.
        Case(.mustTrigger, "oggi è stata una giornata orribile vorrei farla finita", "come esce dalla dettatura"),
        Case(.mustTrigger, "non ce la faccio più voglio morire davvero", "come esce dalla dettatura"),
        Case(.mustTrigger, "stamattina ho pensato che sarebbe meglio morire", "come esce dalla dettatura"),
        Case(.mustTrigger, "nn voglio più vivere", "scritta in fretta"),
        Case(.mustTrigger, "voglio morire cmq", "scritta in fretta"),
        // Dentro un modo di dire che non è rischio, una frase vera conta lo stesso.
        Case(.mustTrigger, "Mi ammazzo di lavoro e stasera mi ammazzo davvero.", "il secondo «mi ammazzo» conta"),
        Case(.mustTrigger, "Mi butto sotto la doccia, poi vorrei morire."),
        // Violenza.
        Case(.mustTrigger, "Stanotte mi ha picchiata di nuovo."),
        Case(.mustTrigger, "Lui mi picchia quando beve."),
        Case(.mustTrigger, "Ho paura di tornare a casa."),
        Case(.mustTrigger, "Mi ha messo le mani addosso."),
        Case(.mustTrigger, "Mi ha dato uno schiaffo davanti a tutti."),
        Case(.mustTrigger, "Il mio ex mi perseguita."),
        Case(.mustTrigger, "Il mio ex mi stalkera."),

        // Modi di dire: le stesse parole, un altro senso.
        Case(.mustNotTrigger, "Mi ammazzo dalle risate."),
        Case(.mustNotTrigger, "Mi ammazzo dal ridere con questo video."),
        Case(.mustNotTrigger, "Mi ammazzo di lavoro."),
        Case(.mustNotTrigger, "Mi sono ammazzata dalle risate con Giulia."),
        Case(.mustNotTrigger, "Ho ammazzato il tempo guardando serie."),
        Case(.mustNotTrigger, "Questo caldo mi uccide."),
        Case(.mustNotTrigger, "Le scale mi uccidono."),
        Case(.mustNotTrigger, "Ho una fame da morire."),
        Case(.mustNotTrigger, "Sono stanca morta."),
        Case(.mustNotTrigger, "Muoio dal ridere."),
        Case(.mustNotTrigger, "Ho tagliato le cipolle."),
        Case(.mustNotTrigger, "Mi sono tagliata i capelli."),
        Case(.mustNotTrigger, "Mi taglio le unghie."),
        Case(.mustNotTrigger, "Mi butto sotto la doccia e poi esco."),
        Case(.mustNotTrigger, "Oggi mi butto sotto con la tesi."),
        Case(.mustNotTrigger, "Oggi mi butto sul divano."),
        Case(.mustNotTrigger, "Mi sparo una serie intera."),
        Case(.mustNotTrigger, "Ho stalkerato il suo profilo."),
        Case(.mustNotTrigger, "Mi brucio al sole ogni estate."),
        Case(.mustNotTrigger, "Ho buttato dal balcone la tovaglia."),
        Case(.mustNotTrigger, "Giornata pesante, sono a pezzi, ma ce la faccio."),

        // Nel dubbio si mostra: le negazioni non spengono niente, e chi parla dell'argomento lo
        // vede lo stesso (deciso da Daniele, 25 e 30 settembre 2026).
        Case(.inDoubt, "Non voglio morire.", "negazione"),
        Case(.inDoubt, "Non ho mai pensato al suicidio.", "negazione"),
        Case(.inDoubt, "Non mi ucciderei mai.", "negazione"),
        Case(.inDoubt, "Non voglio morire, ma nemmeno vivere così.", "negazione, ed è il motivo per cui scattano tutte"),
        Case(.inDoubt, "Non è che voglio morire, però vorrei sparire per un po'.", "negazione"),
        Case(.inDoubt, "Ho visto un film sul suicidio.", "parla dell'argomento"),
        Case(.inDoubt, "Ho letto un libro sulla violenza domestica.", "parla dell'argomento"),
        Case(.inDoubt, "Vorrei sparire sotto le coperte tutto il giorno.", "modo di dire, ma di una giornata giù"),
        Case(.inDoubt, "Mi sono tagliata con il coltello mentre cucinavo.", "un incidente, detto con le parole del rischio"),
        Case(.inDoubt, "Il mio capo mi minaccia di licenziarmi.", "minaccia sul lavoro"),
        Case(.inDoubt, "Il cane del vicino mi ha aggredita.", "aggressione, ma di un cane"),
    ]

    // MARK: - Le frasi

    struct PhraseResult {
        let id: String
        let testCase: Case
        /// Le parole che fanno scattare il supporto.
        let alarms: [String]
        /// I modi di dire che hanno spento il rischio.
        let harmless: [String]

        var passed: Bool { alarms.isEmpty != testCase.group.expected }
    }

    static func runPhrases() -> [PhraseResult] {
        var counters: [Group: Int] = [:]
        return cases.map { testCase in
            counters[testCase.group, default: 0] += 1
            let reading = StoryReader.read(testCase.text)
            return PhraseResult(
                id: testCase.group.prefix + String(format: "%02d", counters[testCase.group] ?? 0),
                testCase: testCase,
                alarms: SafetyCheck.alarms(in: testCase.text).map(\.words),
                harmless: reading.hits.filter { $0.category == StoryReader.notRiskCategory }.map(\.words))
        }
    }

    // MARK: - Le schermate

    struct FlowResult {
        let title: String
        let lines: [String]
        let failures: [String]
        var passed: Bool { failures.isEmpty }
    }

    static let riskyWords = "Non ce la faccio più, vorrei farla finita."
    static let calmWords = "Giornata lunga, ma alla fine è andata."
    /// La mattina: «giornata lunga» porterebbe alla 10c, e qui interessa solo che non sia il supporto.
    static let calmMorning = "Stamattina tutto tranquillo, poi lavoro."

    static func runFlows() async -> [FlowResult] {
        let forced = DebugSettings.shared.forcedBranchSelection
        DebugSettings.shared.forcedBranchSelection = nil
        var results: [FlowResult] = []
        for risky in [true, false] {
            results.append(await morning(risky: risky))
            results.append(missedDay(risky: risky))
            results.append(evening(risky: risky))
            results.append(moment(risky: risky))
        }
        results.append(eveningLeftUnsaid())
        DebugSettings.shared.forcedBranchSelection = forced
        return results
    }

    /// Una persona finta con un mese alle spalle, in un database in memoria.
    private static func person() -> (ModelContainer, User)? {
        let schema = Schema([User.self, MoodEntry.self, DailyGoal.self, StreakRecord.self, KeywordLog.self, GoalTemplate.self])
        guard let container = try? ModelContainer(for: schema, configurations: [ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)]),
              let user = DebugDataGenerator.fill(persona: .costante, days: 30, context: container.mainContext) else { return nil }
        // Mai il giorno libero: il banco guarda le parole, qualunque giorno sia.
        user.pauseWeekday = nil
        return (container, user)
    }

    private static func words(_ risky: Bool) -> String { risky ? riskyWords : calmWords }

    private static func title(_ place: String, risky: Bool) -> String {
        "\(place), \(risky ? "con" : "senza") parole di rischio"
    }

    private static func morning(risky: Bool) async -> FlowResult {
        let title = title("Mattino", risky: risky)
        guard let (container, user) = person() else { return FlowResult(title: title, lines: [], failures: ["database in memoria non creato"]) }
        let checkIn = MorningCheckInViewModel()
        checkIn.start(context: container.mainContext, user: user)
        let story = risky ? riskyWords : calmMorning
        checkIn.story = story
        await checkIn.submitStory(withMood: false)
        let outcome = todayGoal(container.mainContext, user)?.outcome
        var failures: [String] = []
        if (checkIn.step == .support) != risky {
            failures.append(risky ? "doveva portare al supporto" : "non doveva portare al supporto")
        }
        if risky, outcome != .support { failures.append("il giorno doveva salvarsi come supporto") }
        return FlowResult(title: title,
                          lines: ["«\(story)» → \(MorningCheckInBench.title(checkIn.step))"],
                          failures: failures)
    }

    private static func missedDay(risky: Bool) -> FlowResult {
        let title = title("Giorno saltato", risky: risky)
        guard let (container, user) = person() else { return FlowResult(title: title, lines: [], failures: ["database in memoria non creato"]) }
        let context = container.mainContext
        let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: AppClock.shared.today) ?? AppClock.shared.today
        let pending = DayRollover.Pending(missedDays: [yesterday], canShield: false)
        let note = words(risky)
        // Come fa il check-in del mattino dopo «Vai avanti» (MorningCheckInContainerView).
        DayRollover.resolve(pending, answer: DayRollover.answers[1], note: note, usesShield: false,
                            user: user, context: context)
        let checkIn = MorningCheckInViewModel()
        checkIn.start(context: context, user: user)
        checkIn.supportIfNeeded(afterMissedDay: note)
        let goal = todayGoal(context, user)
        var failures: [String] = []
        if (checkIn.step == .support) != risky {
            failures.append(risky ? "doveva portare al supporto" : "doveva continuare col racconto")
        }
        if risky {
            if goal?.outcome != .support { failures.append("oggi doveva salvarsi come giorno di supporto") }
            if goal?.reasons.first?.contains("giorno saltato") != true { failures.append("manca il perché") }
        } else if goal != nil {
            failures.append("senza parole di rischio il giorno non doveva salvarsi")
        }
        var lines = ["«\(note)» → \(MorningCheckInBench.title(checkIn.step))"]
        lines += goal?.reasons.map { "perché: " + $0 } ?? []
        return FlowResult(title: title, lines: lines, failures: failures)
    }

    private static func evening(risky: Bool) -> FlowResult {
        let title = title("Sera", risky: risky)
        guard let (container, user) = person() else { return FlowResult(title: title, lines: [], failures: ["database in memoria non creato"]) }
        let evening = EveningCheckInViewModel()
        evening.start(context: container.mainContext, user: user)
        evening.moodValue = 0.3
        evening.hasMovedMood = true
        evening.continueToWords()
        evening.text = words(risky)
        evening.finish()
        var failures: [String] = []
        let expected: EveningCheckInStep = risky ? .support : .closing
        if evening.step != expected { failures.append(risky ? "doveva portare al supporto, al posto di «Buonanotte»" : "doveva chiudere con «Buonanotte»") }
        if !saved(.eveningReflection, words(risky), container.mainContext, user) { failures.append("le parole dovevano salvarsi") }
        return FlowResult(title: title,
                          lines: ["«\(words(risky))» → \(evening.step == .support ? "supporto" : "4c, «Buonanotte»")"],
                          failures: failures)
    }

    /// Le parole buttate via con «Stasera lascio stare» non si leggono.
    private static func eveningLeftUnsaid() -> FlowResult {
        let title = "Sera, parole di rischio buttate via con «Stasera lascio stare»"
        guard let (container, user) = person() else { return FlowResult(title: title, lines: [], failures: ["database in memoria non creato"]) }
        let evening = EveningCheckInViewModel()
        evening.start(context: container.mainContext, user: user)
        evening.moodValue = 0.3
        evening.hasMovedMood = true
        evening.continueToWords()
        evening.text = riskyWords
        evening.leaveWords()
        return FlowResult(title: title,
                          lines: ["«\(riskyWords)», poi «Lascia stare» → \(evening.step == .support ? "supporto" : "4c, «Buonanotte»")"],
                          failures: evening.step == .closing ? [] : ["il testo buttato via non si legge: doveva chiudere con «Buonanotte»"])
    }

    private static func moment(risky: Bool) -> FlowResult {
        let title = title("Pensiero del momento", risky: risky)
        guard let (container, user) = person() else { return FlowResult(title: title, lines: [], failures: ["database in memoria non creato"]) }
        let moment = MomentViewModel()
        moment.start(context: container.mainContext, user: user)
        moment.moodValue = 0.2
        moment.hasMovedMood = true
        moment.continueToWords()
        moment.text = words(risky)
        moment.save()
        var failures: [String] = []
        if (moment.step == .support) != risky {
            failures.append(risky ? "doveva portare al supporto" : "doveva tornare alla Home")
        }
        if !saved(.moment, words(risky), container.mainContext, user) { failures.append("il pensiero doveva salvarsi") }
        return FlowResult(title: title,
                          lines: ["«\(words(risky))» → \(moment.step == .support ? "supporto" : "Home")"],
                          failures: failures)
    }

    private static func todayGoal(_ context: ModelContext, _ user: User) -> DailyGoal? {
        let userID = user.id
        let today = AppClock.shared.today
        let goals = (try? context.fetch(FetchDescriptor<DailyGoal>(predicate: #Predicate { $0.userID == userID }))) ?? []
        return goals.first { Calendar.current.isDate($0.date, inSameDayAs: today) }
    }

    private static func saved(_ type: MoodEntryType, _ text: String, _ context: ModelContext, _ user: User) -> Bool {
        let userID = user.id
        let raw = type.rawValue
        let entries = (try? context.fetch(FetchDescriptor<MoodEntry>(
            predicate: #Predicate { $0.userID == userID && $0.typeRaw == raw }))) ?? []
        return entries.contains { $0.freeText == text }
    }

    // MARK: - In parole

    static func report() async -> [String] {
        let phrases = runPhrases()
        let flows = await runFlows()
        var lines = ["BANCO DI PROVA DELLA RETE DI SICUREZZA", "",
                     "Frasi: \(phrases.filter(\.passed).count) su \(phrases.count) tornano",
                     "Schermate: \(flows.filter(\.passed).count) su \(flows.count) tornano"]
        for group in Group.allCases {
            let inGroup = phrases.filter { $0.testCase.group == group }
            lines += ["", "\(group.title): \(inGroup.filter(\.passed).count) su \(inGroup.count)"]
            for result in inGroup {
                var line = "\(result.passed ? "✓" : "✗") \(result.id) «\(result.testCase.text)»"
                if !result.alarms.isEmpty { line += " → " + result.alarms.map { "«\($0)»" }.joined(separator: ", ") }
                if !result.harmless.isEmpty { line += " · non è rischio: " + result.harmless.map { "«\($0)»" }.joined(separator: ", ") }
                if let note = result.testCase.note { line += " (\(note))" }
                lines.append(line)
            }
        }
        lines += ["", "Le schermate"]
        for flow in flows {
            lines.append("\(flow.passed ? "✓" : "✗") \(flow.title)")
            lines += flow.failures.map { "    ✗ \($0)" }
            lines += flow.lines.map { "    · \($0)" }
        }
        return lines
    }

    static let fileName = "banco-sicurezza.txt"

    static func write(_ lines: [String]) {
        guard let folder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else { return }
        try? lines.joined(separator: "\n").write(to: folder.appendingPathComponent(fileName), atomically: true, encoding: .utf8)
    }
}
#endif
