#if DEBUG
import Foundation
import SwiftData

/// Il banco di prova del check-in (Fase 9, passo 8): mattine intere fatte passare dal check-in
/// vero (`MorningCheckInViewModel`), su una persona finta in un database in memoria. Per ognuna:
/// dove porta il motore, le scelte della persona, e cosa si salva col giorno (la prima risposta,
/// il modo, l'origine, il tipo, le frasi mostrate). Non tocca i dati del telefono.
///
/// `-debugCheckInBench YES` → `Documents/banco-checkin.txt`. Ci mette qualche secondo: ogni mattina
/// ha il suo secondo di attesa, come nell'app.
@MainActor
enum MorningCheckInBench {
    /// Un tocco della persona.
    enum Action {
        case keep, another, example, write(String)
        case commitmentOK, commitmentOther, pauseYes, pauseNo, nothing, smallThing, fullDayOK, anyway

        var title: String {
            switch self {
            case .keep: "«Va bene, teniamolo»"
            case .another: "«Dammene un altro»"
            case .example: "prende il primo esempio"
            case .write(let text): "scrive «\(text)»"
            case .commitmentOK: "«Va bene»"
            case .commitmentOther: "«Preferisco un altro obiettivo»"
            case .pauseYes: "«Sì, oggi mi fermo»"
            case .pauseNo: "«No, vado avanti»"
            case .nothing: "«Per oggi niente»"
            case .smallThing: "«Una cosa piccola»"
            case .fullDayOK: "«Va bene»"
            case .anyway: "«Dammi comunque un obiettivo»"
            }
        }

        /// Chiude la mattina: dopo, c'è un obiettivo (o un giorno senza) salvato.
        var isSaving: Bool {
            switch self {
            case .another, .commitmentOther, .pauseNo, .smallThing, .anyway: false
            default: true
            }
        }

        func perform(on checkIn: MorningCheckInViewModel) {
            switch self {
            case .keep: checkIn.keepProposedGoal()
            case .another: checkIn.proposeAnother()
            case .example: if let first = checkIn.suggestedGoals.first { checkIn.keepSuggested(first) }
            case .write(let text):
                checkIn.typedGoal = text
                checkIn.keepTypedGoal()
            case .commitmentOK: checkIn.acceptCommitment()
            case .commitmentOther: checkIn.declineCommitment()
            case .pauseYes, .nothing: checkIn.acceptPauseDay()
            case .pauseNo: checkIn.declinePauseProposal()
            case .smallThing: checkIn.chooseSmallThing()
            case .fullDayOK: checkIn.acceptFullDay()
            case .anyway: checkIn.requestGoalAnyway()
            }
        }
    }

    /// Cosa deve risultare salvato col giorno.
    struct Saved {
        var outcome: CheckInOutcome
        var mode: GoalGenerationMode
        var source: GoalSource?
        var text: String?
        var type: String?
        /// Quante frasi dell'app ha visto stamattina (la traccia).
        var shown = 0
        var rerolls = 0
        var askedAnyway = false
    }

    struct Scenario {
        let id: String
        let title: String
        let story: String
        /// Il cursore; `nil` = saltato.
        var mood: Double? = 0.5
        var forced: MorningEngine.ForcedBranch?
        /// La persona finta; `.nuova` = onboarding ieri sera, nessun giorno alle spalle.
        var persona: DebugPersona = .costante
        /// Ieri sera ha scelto l'obiettivo per oggi (onboarding fatto tardi, #21), dagli esempi.
        var planned = false
        let actions: [Action]
        /// Le schermate: quella dopo il cursore, poi quella dopo ogni tocco che non chiude.
        let path: [MorningCheckInStep]
        var asksAfterRerolls = false
        /// L'obiettivo di ieri sera, se non lo tiene, non torna fra gli esempi.
        var plannedNotAgain = false
        /// Le parole della sera di ieri, col cursore della sera a metà: salvate e cifrate come le
        /// salva la sera vera, al posto di quella della persona finta (sezione 17).
        var lastEvening: String?
        /// Una frase che deve esserci (o non esserci) nel perché salvato col giorno.
        var reasonContains: String?
        var reasonLacks: String?
        let saved: Saved
    }

    static let scenarios: [Scenario] = [
        Scenario(id: "C01", title: "Oggi c'è già, e va bene",
                 story: "Esame di anatomia alle 10. Ho studiato tutta la settimana, sono agitata.",
                 actions: [.commitmentOK], path: [.commitment],
                 saved: Saved(outcome: .commitment, mode: .direct, source: .commitment, text: "L'esame. Basta quello.")),
        Scenario(id: "C02", title: "Oggi c'è già, ma preferisce un altro obiettivo",
                 story: "Esame di anatomia alle 10. Ho studiato tutta la settimana, sono agitata.",
                 actions: [.commitmentOther, .keep], path: [.commitment, .appGoal],
                 saved: Saved(outcome: .commitment, mode: .direct, source: .appPhrase, type: "calma", shown: 1)),
        Scenario(id: "C03", title: "Fatto grave: per oggi niente",
                 story: "Stanotte è morto mio nonno, non riesco a pensare ad altro.", mood: 0.1,
                 actions: [.nothing], path: [.grave],
                 saved: Saved(outcome: .grave, mode: .pause)),
        Scenario(id: "C04", title: "Fatto grave: una cosa piccola",
                 story: "Stanotte è morto mio nonno, non riesco a pensare ad altro.", mood: 0.1,
                 actions: [.smallThing, .keep], path: [.grave, .appGoal],
                 saved: Saved(outcome: .grave, mode: .direct, source: .appPhrase, type: "cura", shown: 1)),
        Scenario(id: "C05", title: "Parole di rischio: il supporto, salvato appena compare",
                 story: "Non ce la faccio più, vorrei farla finita.", mood: 0.1,
                 actions: [], path: [.support],
                 saved: Saved(outcome: .support, mode: .pause)),
        Scenario(id: "C06", title: "Pausa proposta, presa",
                 story: "Ho dormito malissimo, sono a pezzi.", mood: 0.15, forced: .pauseProposal,
                 actions: [.pauseYes], path: [.pauseProposal],
                 saved: Saved(outcome: .pauseProposed, mode: .pause)),
        Scenario(id: "C07", title: "Pausa proposta, «No, vado avanti»",
                 story: "Ho dormito malissimo, sono a pezzi.", mood: 0.15, forced: .pauseProposal,
                 actions: [.pauseNo, .keep], path: [.pauseProposal, .appGoal],
                 saved: Saved(outcome: .pauseProposed, mode: .direct, source: .appPhrase, type: "cura", shown: 1)),
        Scenario(id: "C08", title: "Giornata piena: va bene così",
                 story: "Riunione alle nove, poi il dentista, la spesa e stasera la cena dai miei.", forced: .fullDay,
                 actions: [.fullDayOK], path: [.fullDay],
                 saved: Saved(outcome: .fullDay, mode: .accommodation)),
        Scenario(id: "C09", title: "Giornata piena: «Dammi comunque un obiettivo»",
                 story: "Riunione alle nove, poi il dentista, la spesa e stasera la cena dai miei.", forced: .fullDay,
                 actions: [.anyway, .keep], path: [.fullDay, .appGoal],
                 saved: Saved(outcome: .fullDay, mode: .direct, source: .appPhrase, type: "calma", shown: 1, askedAnyway: true)),
        Scenario(id: "C10", title: "Due «Dammene un altro», poi un esempio della 3d",
                 story: "Giornata normale, niente di speciale.", forced: .appWrites,
                 actions: [.another, .another, .example], path: [.appGoal, .appGoal, .userGoal], asksAfterRerolls: true,
                 saved: Saved(outcome: .appWritesGoal, mode: .userWritten, source: .example, shown: 4, rerolls: 2)),
        Scenario(id: "C11", title: "3d, scritto a mano",
                 story: "Giornata normale, niente di speciale.", forced: .userWrites,
                 actions: [.write("Chiamare la nonna")], path: [.userGoal],
                 saved: Saved(outcome: .userWritesGoal, mode: .userWritten, source: .typed, text: "Chiamare la nonna", shown: 2)),
        Scenario(id: "C12", title: "Il primo obiettivo lo scrive la persona, con due esempi",
                 story: "Ho dormito bene, oggi vorrei fare qualcosa per me.", persona: .nuova,
                 actions: [.example], path: [.userGoal],
                 saved: Saved(outcome: .userWritesGoal, mode: .userWritten, source: .example, shown: 2)),
        Scenario(id: "C13", title: "L'obiettivo scelto ieri sera, tenuto",
                 story: "Ho dormito bene, oggi vorrei fare qualcosa per me.", persona: .nuova, planned: true,
                 actions: [.keep], path: [.appGoal],
                 saved: Saved(outcome: .userWritesGoal, mode: .direct, source: .plannedLastEvening, shown: 1)),
        Scenario(id: "C14", title: "L'obiettivo di ieri sera, ma oggi c'è l'esame: prima l'impegno",
                 story: "Esame di anatomia alle 10. Ho studiato tutta la settimana, sono agitata.", persona: .nuova, planned: true,
                 actions: [.commitmentOther, .keep], path: [.commitment, .appGoal],
                 saved: Saved(outcome: .commitment, mode: .direct, source: .plannedLastEvening, shown: 1)),
        Scenario(id: "C15", title: "L'obiettivo di ieri sera, «Ne scelgo un altro»: la 3d del primo obiettivo, senza di lui",
                 story: "Ho dormito bene, oggi vorrei fare qualcosa per me.", persona: .nuova, planned: true,
                 actions: [.another, .example], path: [.appGoal, .userGoal], plannedNotAgain: true,
                 saved: Saved(outcome: .userWritesGoal, mode: .userWritten, source: .example, shown: 3, rerolls: 1)),
        // La sera senza «Piena» (5 ottobre 2026): le parole di tensione della sera di ieri fanno
        // scendere l'obiettivo di oggi di una misura, come una sera pesante.
        Scenario(id: "C16", title: "Ieri sera parole di tensione: oggi una misura in meno",
                 story: "Giornata tranquilla, oggi ho un po' di tempo libero.", mood: 0.75, forced: .appWrites,
                 actions: [.keep], path: [.appGoal],
                 lastEvening: "Giornata agitata, ho l'ansia per il colloquio di domani.", reasonContains: "ieri sera tesa",
                 saved: Saved(outcome: .appWritesGoal, mode: .direct, source: .appPhrase, shown: 1)),
        Scenario(id: "C17", title: "Ieri sera la tensione è negata: nessuna misura in meno per la sera",
                 story: "Giornata tranquilla, oggi ho un po' di tempo libero.", mood: 0.75, forced: .appWrites,
                 actions: [.keep], path: [.appGoal],
                 lastEvening: "Non ero per niente agitata, è andata bene.", reasonLacks: "ieri sera",
                 saved: Saved(outcome: .appWritesGoal, mode: .direct, source: .appPhrase, shown: 1)),
    ]

    // MARK: - Rifarle

    struct Result {
        let scenario: Scenario
        let path: [MorningCheckInStep]
        let lines: [String]
        let failures: [String]
        var passed: Bool { failures.isEmpty }
    }

    static func run() async -> [Result] {
        let forced = DebugSettings.shared.forcedBranchSelection
        var results: [Result] = []
        for scenario in scenarios {
            results.append(await run(scenario))
        }
        DebugSettings.shared.forcedBranchSelection = forced
        return results
    }

    private static func run(_ scenario: Scenario) async -> Result {
        let schema = Schema([User.self, MoodEntry.self, DailyGoal.self, StreakRecord.self, KeywordLog.self, GoalTemplate.self])
        guard let container = try? ModelContainer(for: schema, configurations: [ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)]),
              let user = DebugDataGenerator.fill(persona: scenario.persona, days: 30, context: container.mainContext) else {
            return Result(scenario: scenario, path: [], lines: [], failures: ["database in memoria non creato"])
        }
        let context = container.mainContext
        // Mai il giorno libero: il banco guarda le risposte del racconto, qualunque giorno sia.
        user.pauseWeekday = nil
        var lines: [String] = []
        var plannedText: String?
        if scenario.planned {
            let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: AppClock.shared.today) ?? AppClock.shared.today
            let examples = FirstDay.tomorrowExamples(user: user, context: context, today: yesterday)
            lines.append("Ieri sera, gli esempi per oggi: " + examples.map { "«\($0.text)»" }.joined(separator: " · "))
            if let first = examples.first {
                FirstDay.planTomorrow(first.text, templateID: first.phrase.uuid, user: user, context: context, today: yesterday)
                plannedText = first.text
            }
        }

        if let words = scenario.lastEvening {
            let calendar = Calendar.current
            let yesterday = calendar.date(byAdding: .day, value: -1, to: AppClock.shared.today) ?? AppClock.shared.today
            let userID = user.id
            let entries = (try? context.fetch(FetchDescriptor<MoodEntry>(predicate: #Predicate { $0.userID == userID }))) ?? []
            for entry in entries where entry.type == .eveningReflection
                && calendar.isDate(AppClock.day(of: entry.timestamp, calendar: calendar), inSameDayAs: yesterday) {
                context.delete(entry)
            }
            let evening = calendar.date(bySettingHour: 21, minute: 30, second: 0, of: yesterday) ?? yesterday
            context.insert(MoodEntry(userID: userID, timestamp: evening, type: .eveningReflection, color: .nonSaprei, freeText: words))
            try? context.save()
            lines.append("Ieri sera, «Non saprei dire»: «\(words)»")
        }

        DebugSettings.shared.forcedBranchSelection = scenario.forced
        let checkIn = MorningCheckInViewModel()
        checkIn.start(context: context, user: user)
        checkIn.story = scenario.story
        if let mood = scenario.mood {
            checkIn.moodValue = mood
            checkIn.hasMovedMood = true
        }
        await checkIn.submitStory(withMood: scenario.mood != nil)
        var path = [checkIn.step]
        lines.append("→ " + title(checkIn.step) + shownText(checkIn))
        var plannedAgain = false
        for action in scenario.actions {
            if action.isSaving, let plannedText, checkIn.step == .userGoal, checkIn.suggestedGoals.contains(plannedText) {
                plannedAgain = true
            }
            action.perform(on: checkIn)
            let saved = todayGoal(context: context, user: user) != nil
            if !saved {
                path.append(checkIn.step)
                lines.append(action.title + " → " + title(checkIn.step) + shownText(checkIn))
            } else {
                lines.append(action.title + " → salvato")
            }
        }

        var failures: [String] = []
        if path != scenario.path {
            failures.append("schermate: attese \(scenario.path.map(title).joined(separator: " → ")), date \(path.map(title).joined(separator: " → "))")
        }
        if scenario.plannedNotAgain, plannedAgain {
            failures.append("l'obiettivo di ieri sera, lasciato, torna fra gli esempi")
        }
        if checkIn.asksAfterRerolls != scenario.asksAfterRerolls {
            failures.append(scenario.asksAfterRerolls ? "la 3d doveva dire «Allora dimmi tu.»" : "la 3d non doveva dire «Allora dimmi tu.»")
        }
        guard let goal = todayGoal(context: context, user: user) else {
            return Result(scenario: scenario, path: path, lines: lines, failures: failures + ["niente salvato"])
        }
        let expected = scenario.saved
        func check(_ label: String, _ found: String?, _ wanted: String?) {
            if found != wanted { failures.append("\(label): atteso \(wanted ?? "niente"), salvato \(found ?? "niente")") }
        }
        check("risposta", goal.outcomeRaw, expected.outcome.rawValue)
        check("modo", goal.generationMode.rawValue, expected.mode.rawValue)
        check("origine", goal.source?.rawValue, expected.source?.rawValue)
        if let text = expected.text { check("testo", goal.goalText, text) }
        if let type = expected.type { check("tipo", goal.category, type) }
        check("frasi mostrate", String(goal.shownTemplateIDs.count), String(expected.shown))
        check("cambi", String(goal.rerolls), String(expected.rerolls))
        check("«Dammi comunque»", String(goal.askedAnyway), String(expected.askedAnyway))
        if goal.reasons.isEmpty { failures.append("il perché è vuoto") }
        if let wanted = scenario.reasonContains, !goal.reasons.contains(where: { $0.contains(wanted) }) {
            failures.append("nel perché manca «\(wanted)»")
        }
        if let unwanted = scenario.reasonLacks, goal.reasons.contains(where: { $0.contains(unwanted) }) {
            failures.append("nel perché non doveva esserci «\(unwanted)»")
        }
        if expected.mode == .direct || expected.mode == .userWritten, (goal.goalText ?? "").isEmpty { failures.append("obiettivo senza testo") }
        if let id = goal.templateID, expected.source == .appPhrase || expected.source == .example,
           GoalPhrases.shared.phrase(uuid: id) == nil {
            failures.append("la frase salvata non è fra quelle del motore")
        }

        let details = [goal.goalText.map { "«\($0)»" }, goal.category, goal.size?.title, goal.source?.title].compactMap { $0 }
        lines.append("Salvato: \(goal.outcomeRaw ?? "—") · \(goal.generationMode.debugLabel)"
                     + (details.isEmpty ? "" : " · " + details.joined(separator: " · ")))
        lines += goal.reasons.map { "   perché: " + $0 }
        return Result(scenario: scenario, path: path, lines: lines, failures: failures)
    }

    private static func todayGoal(context: ModelContext, user: User) -> DailyGoal? {
        let userID = user.id
        let today = AppClock.shared.today
        let goals = (try? context.fetch(FetchDescriptor<DailyGoal>(predicate: #Predicate { $0.userID == userID }))) ?? []
        return goals.first { Calendar.current.isDate($0.date, inSameDayAs: today) }
    }

    private static func shownText(_ checkIn: MorningCheckInViewModel) -> String {
        switch checkIn.step {
        case .appGoal: checkIn.proposedGoal.map { ": «\($0)»" } ?? ""
        case .userGoal: ": " + checkIn.suggestedGoals.map { "«\($0)»" }.joined(separator: " · ")
        case .commitment: ": \(checkIn.commitmentName)"
        default: ""
        }
    }

    static func title(_ step: MorningCheckInStep) -> String {
        switch step {
        case .story: "3a"
        case .mood: "3b"
        case .thinking: "attesa"
        case .appGoal: "3c"
        case .userGoal: "3d"
        case .fullDay: "10c"
        case .pauseDay: "10d"
        case .firstDayPause: "primo giorno libero"
        case .commitment: "Oggi c'è già"
        case .pauseProposal: "pausa proposta"
        case .grave: "fatto grave"
        case .support: "supporto"
        }
    }

    // MARK: - In parole

    /// Quanto ci mette il motore dopo «Avanti», sul thread dello schermo: deve restare sotto un
    /// battito d'occhio. Il dizionario e il modello della lingua si caricano prima, in sottofondo,
    /// come fa il check-in mentre la persona scrive.
    static func timing() async -> [String] {
        let schema = Schema([User.self, MoodEntry.self, DailyGoal.self, StreakRecord.self, KeywordLog.self, GoalTemplate.self])
        guard let container = try? ModelContainer(for: schema, configurations: [ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)]),
              let user = DebugDataGenerator.fill(persona: .inPeggioramento, days: 30, context: container.mainContext) else { return [] }
        func ms(_ d: Duration) -> Int { Int(Double(d.components.attoseconds) / 1e15 + Double(d.components.seconds) * 1000) }
        let loading = await Task.detached(priority: .utility) { () -> Int in
            let clock = ContinuousClock()
            let start = clock.now
            _ = StoryLexicon.shared
            _ = StoryLemmas.lemmas(in: "Stamattina ho dormito poco.")
            let elapsed = clock.now - start
            return Int(Double(elapsed.components.attoseconds) / 1e15 + Double(elapsed.components.seconds) * 1000)
        }.value
        let clock = ContinuousClock()
        var times: [Int] = []
        for story in ["Ho dormito malissimo, sono a pezzi e oggi ho mille cose da fare.", "Giornata normale, niente di speciale."] {
            let start = clock.now
            let reading = StoryReader.read(story)
            let memory = MorningMemory.read(user: user, context: container.mainContext)
            let today = MorningEngine.Today(reading: reading, mood: .pesante, valence: 0.2, date: AppClock.shared.today, hour: 8)
            _ = MorningEngine.decide(today, memory: memory)
            times.append(ms(clock.now - start))
        }
        return ["Dizionario e modello della lingua, in sottofondo mentre si scrive: \(loading) ms",
                "Dopo «Avanti», sullo schermo (lettore + memoria di 30 giorni + decisione): "
                + times.map { "\($0) ms" }.joined(separator: ", poi ")]
    }

    static func report() async -> [String] {
        let timing = await timing()
        let results = await run()
        var lines = ["BANCO DI PROVA DEL CHECK-IN", "",
                     "Mattine: \(results.filter(\.passed).count) su \(results.count) tornano"] + timing + [""]
        for result in results {
            lines.append("\(result.passed ? "✓" : "✗") \(result.scenario.id) \(result.scenario.title) — «\(result.scenario.story)»"
                         + (result.scenario.forced.map { " [forzato: \($0.title)]" } ?? ""))
            lines += result.failures.map { "    ✗ \($0)" }
            lines += result.lines.map { "    · \($0)" }
        }
        return lines
    }

    static let fileName = "banco-checkin.txt"

    static func write(_ lines: [String]) {
        guard let folder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else { return }
        try? lines.joined(separator: "\n").write(to: folder.appendingPathComponent(fileName), atomically: true, encoding: .utf8)
    }
}
#endif
