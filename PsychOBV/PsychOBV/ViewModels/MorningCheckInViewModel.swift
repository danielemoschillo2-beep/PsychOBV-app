import Foundation
import SwiftData
import Observation

enum MorningCheckInStep {
    case story        // 3a
    case mood         // 3b — cursore «Come ti senti?», facoltativo
    /// «Sto leggendo quello che hai scritto»: un secondo, prima della risposta.
    case thinking
    case appGoal      // 3c, obiettivo scritto
    case userGoal     // 3d
    case fullDay      // 10c
    case pauseDay     // 10d
    /// Il primo giorno vero cade nel giorno libero: prima di darlo, si chiede (issue #16).
    case firstDayPause
    // Le risposte nuove del motore (Fase 9, passo 8).
    case commitment     // «Oggi c'è già»
    case pauseProposal  // giorni faticosi di fila: la pausa proposta
    case grave          // un fatto grave: «Mi dispiace»
    case support        // parole di rischio o di violenza
}

@Observable
@MainActor
final class MorningCheckInViewModel {
    var step: MorningCheckInStep = .story
    var story: String = ""
    var typedGoal: String = ""

    /// `true` se almeno una parte del testo arriva dalla dettatura.
    var usedDictation = false

    /// Cursore di 3b. Parte a metà ma conta solo se la persona lo muove.
    var moodValue: Double = 0.5
    var hasMovedMood = false

    /// 3c in una giornata piena, dopo un periodo tranquillo: la schermata lo dice («OGGI È
    /// PIENA»). La accende il motore; la galleria del pannello di test la accende a mano.
    var proposesForFullDay = false

    /// Domanda del giorno: la stessa per tutta la giornata (data percepita dall'app).
    private(set) var question = MorningQuestion.forDay(AppClock.shared.today)

    /// Il testo della 3c: la frase scelta dal motore, o l'obiettivo di ieri sera.
    private(set) var proposedGoal: String?
    private(set) var pauseDayName: String = ""

    // Fase 9, passo 8: il motore.
    /// La mattina com'è arrivata al motore (il racconto letto, il cursore, l'ora) e le ultime due
    /// settimane: servono ancora dopo la prima risposta, per «Dammene un altro» e per le strade
    /// che la persona sceglie.
    private var today: MorningEngine.Today?
    private var memory: MemoryReading?
    /// La prima risposta del motore: è quella che si salva col giorno.
    private var decision: MorningDecision?
    /// La risposta che si sta mostrando. Dopo «No, vado avanti» o «Preferisco un altro obiettivo»
    /// non è più la prima; «Dammene un altro» parte da lei.
    private var current: MorningDecision?
    /// La frase della 3c.
    private var proposal: MorningEngine.Proposal?
    /// I due esempi della 3d.
    private var examples: [MorningEngine.Proposal] = []
    /// Le frasi viste in 3c stamattina: «Dammene un altro» cambia tipo rispetto a tutte.
    private var proposedPhrases: [GoalPhrases.Phrase] = []
    /// Tutte le frasi mostrate stamattina, anche quelle non tenute: per una settimana non tornano.
    private var shownIDs: [UUID] = []
    /// Il perché di tutta la mattina, in ordine: la risposta, le frasi mostrate, le scelte della
    /// persona. Si salva cifrato con l'obiettivo e si legge nell'esportazione.
    private var reasons: [String] = []

    /// Quante volte «Dammene un altro» (o «Ne scelgo un altro») stamattina.
    private var rerolls = 0
    /// 10c: la giornata era piena, ma la persona ha chiesto l'obiettivo lo stesso.
    private var askedAnyway = false
    /// Dopo due «Dammene un altro» la 3d chiede con altre parole: «Allora dimmi tu.»
    private(set) var asksAfterRerolls = false
    /// La linea in alto si è già riempita, nell'attesa: le schermate dopo partono piene.
    private var lineFilled = false

    private var context: ModelContext?
    private var user: User?
    /// Come vuole essere chiamata, per il saluto (passo 6). `nil` se non l'ha detto.
    var userName: String? { user?.name }

    /// L'attesa prima della risposta: il motore risponde subito, ma una risposta istantanea
    /// sembra non aver letto (deciso da Daniele, 29 settembre 2026).
    static let readingPause: Duration = .seconds(1)

    private var trimmedStory: String {
        story.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var canSubmitStory: Bool {
        !trimmedStory.isEmpty
    }

    /// Quanto può essere lungo un obiettivo scritto a mano (3d). «Una cosa piccola, basta una
    /// riga»: 120 caratteri stanno interi nella Home anche sugli iPhone piccoli senza dover
    /// scorrere. Oltre, il testo non entra più: niente schermate rotte da un testo infinito.
    static let goalCharacterLimit = 120

    var canKeepTypedGoal: Bool {
        !typedGoal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// Gli esempi della 3d, come si mostrano.
    var suggestedGoals: [String] { examples.map(\.text) }

    /// «Oggi c'è già»: il nome dell'impegno, «l'esame».
    var commitmentName: String { current?.commitment?.name ?? "" }

    /// Da dove si riempie la linea in alto: tre quarti dopo il cursore, metà il primo giorno
    /// (quando il cursore non c'è), da piena se si è già riempita nell'attesa.
    var progressFrom: Double { lineFilled ? 1 : (carriedMood == nil ? 0.75 : 0.5) }

    /// Il colore scelto sul cursore, `nil` se è stato saltato: le schermate che vengono dopo
    /// si tingono di questo, invece di avere un colore fisso.
    var chosenMood: MoodColor? {
        carriedMood?.color ?? (hasMovedMood ? MoodScale.moodColor(for: moodValue) : nil)
    }

    /// La posizione del cursore, per l'intensità del colore. `nil` se saltato, e per un
    /// «Piena, troppo» arrivato dall'onboarding di un profilo fatto prima del 1 ottobre 2026.
    var chosenValence: Double? {
        carriedMood.map { $0.valence } ?? (hasMovedMood ? moodValue : nil)
    }

    /// Il giorno dell'onboarding l'umore è appena stato chiesto (2c): il primo check-in non lo
    /// richiede e usa quello (issue #11). Dal giorno dopo il cursore torna al suo posto.
    private(set) var carriedMood: (color: MoodColor, valence: Double?)?

    /// L'obiettivo scelto ieri sera per oggi (onboarding fatto tardi, issue #21).
    private(set) var plannedGoal: (text: String, templateID: UUID?)?
    /// La proposta in 3c è quella di ieri sera: cambiano l'etichetta e il secondo tasto.
    private(set) var proposesPlanned = false
    /// «Comincio oggi» nel primo giorno che cade nel giorno libero (#16).
    private var startsDespitePause = false

    func start(context: ModelContext, user: User) {
        self.context = context
        self.user = user

        // Il dizionario del lettore si carica adesso, in sottofondo, mentre la persona scrive.
        StoryReader.warmUp()

        let userID = user.id
        if let initial = user.initialMood,
           AppClock.isDate(user.creationDate, inDay: AppClock.shared.today) {
            let morningStory = MoodEntryType.morningStory.rawValue
            let dayStart = AppClock.start(of: AppClock.shared.today)
            let answeredToday = ((try? context.fetchCount(FetchDescriptor<MoodEntry>(
                predicate: #Predicate { $0.userID == userID && $0.typeRaw == morningStory && $0.timestamp >= dayStart }
            ))) ?? 0) > 0
            carriedMood = answeredToday ? nil : (initial, user.initialMoodValue)
        } else {
            carriedMood = nil
        }
        question = MorningQuestion.forDay(AppClock.shared.today)

        // L'obiettivo di ieri sera vale solo per oggi: se è rimasto indietro, si toglie.
        let today = AppClock.shared.today
        plannedGoal = user.plannedGoal(for: today)
        if plannedGoal == nil, let date = user.plannedGoalDate, date < today {
            user.clearPlannedGoal()
            try? context.save()
        }

        // Sempre valorizzato: il ramo 10d può arrivare anche dal motore, non solo da qui.
        pauseDayName = Self.weekdayName(
            user.pauseWeekday ?? Calendar.current.component(.weekday, from: today)
        )
        if isTodayPauseDay {
            // Il primo giorno vero non si regala alla pausa senza chiedere (#16).
            step = FirstDay.hasNeverStarted(user: user, context: context) ? .firstDayPause : .pauseDay
        }

        #if DEBUG
        // `-debugMood 0.08`: parte col cursore già lì (0 = molto pesante, 1 = molto bene).
        // Serve a provare gli sfondi senza dover trascinare a mano.
        let presetMood = UserDefaults.standard.double(forKey: "debugMood")
        if presetMood > 0 {
            moodValue = min(presetMood, 1)
            hasMovedMood = true
        }
        // `-debugStory "racconto"`: il racconto è già scritto e il check-in va avanti da solo, come
        // dopo «Ho finito» e «Avanti» (col cursore di `-debugMood`, o saltato). Per rifare una
        // mattina precisa e per le tavole di schermate.
        if step == .story, let text = UserDefaults.standard.string(forKey: "debugStory"), !text.isEmpty {
            story = text
            Task {
                if carriedMood != nil { finishStory() } else { await submitStory(withMood: hasMovedMood) }
            }
        }
        #endif
    }

    /// Il giorno libero si guarda sul **giorno dell'app**, che comincia alle 4, come fanno la
    /// memoria e il passaggio di giornata. Prima si guardava l'orologio: fra mezzanotte e le 4 il
    /// giorno libero compariva la notte prima, e non nella sua (issue #41, 10 novembre 2026).
    private var isTodayPauseDay: Bool {
        guard let pauseWeekday = user?.pauseWeekday else { return false }
        return Calendar.current.component(.weekday, from: AppClock.shared.today) == pauseWeekday
    }

    /// #16 — «Comincio oggi»: il giorno libero si salta, si fa il check-in normale.
    func startDespitePause() {
        startsDespitePause = true
        step = .story
    }

    /// #16 — «Mi tengo il giorno libero»: la 10d, come sempre.
    func keepPauseDay() {
        step = .pauseDay
    }

    /// «Ho finito» in 3a: prima di rispondere, la domanda sull'umore. Il giorno
    /// dell'onboarding no: l'umore c'è già (vedi `carriedMood`), si va dritti alla risposta.
    func finishStory() {
        if let carriedMood {
            Task { await submit(color: carriedMood.color, valence: carriedMood.valence) }
        } else {
            step = .mood
        }
    }

    /// «Avanti» (`withMood: true`) o «Salta» in 3b: salva la mattina, chiede al motore e porta
    /// alla sua risposta.
    func submitStory(withMood: Bool) async {
        let valence = withMood && hasMovedMood ? moodValue : nil
        await submit(color: valence.map(MoodScale.moodColor(for:)), valence: valence)
    }

    private func submit(color: MoodColor?, valence: Double?) async {
        saveMorningStory(color: color, valence: valence)
        guard let context, let user else { return }

        // Il motore (Fase 9): il racconto si legge qui, sul telefono, e non va da nessun'altra parte.
        let time = Calendar.current.dateComponents([.hour, .minute], from: AppClock.shared.now)
        let today = MorningEngine.Today(
            reading: StoryReader.read(trimmedStory), mood: color, valence: valence,
            moodFromOnboarding: carriedMood != nil, date: AppClock.shared.today,
            hour: time.hour ?? 8, minute: time.minute ?? 0,
            isPauseDay: isTodayPauseDay && !startsDespitePause, seed: user.id.uuidString
        )
        var memory = MorningMemory.read(user: user, context: context)
        // L'obiettivo scelto ieri sera l'ha già visto: se non lo tiene, non torna fra le proposte.
        if let planned = plannedGoal?.templateID { memory.recentTemplateIDs.insert(planned) }
        #if DEBUG
        // Ramo forzato dal pannello di test: ogni schermata si vede senza indovinare il racconto.
        let decision = DebugSettings.forcedBranch.map { MorningEngine.forced($0, today: today, memory: memory) }
            ?? MorningEngine.decide(today, memory: memory)
        #else
        let decision = MorningEngine.decide(today, memory: memory)
        #endif
        self.today = today
        self.memory = memory
        self.decision = decision
        reasons = decision.reasons

        // Prima della risposta, l'attesa. Il supporto e il fatto grave arrivano subito.
        if decision.response != .support, decision.response != .grave {
            step = .thinking
            try? await Task.sleep(for: Self.readingPause)
            guard step == .thinking else { return }
            lineFilled = true
        }
        step = answer(decision)
    }

    /// La schermata di una risposta del motore, con quello che le serve.
    private func answer(_ decision: MorningDecision) -> MorningCheckInStep {
        current = decision
        switch decision.response {
        case .support:
            // Il giorno ha subito la sua risposta: se l'app si chiude qui, alla prossima apertura
            // c'è la Home con Parliamone, non un racconto da rifare.
            saveGoal(text: nil, mode: .pause, templateID: nil, source: nil)
            return .support
        case .pauseDay:
            return .pauseDay
        case .grave:
            return .grave
        case .commitment:
            return .commitment
        case .fullDay:
            return .fullDay
        case .pauseProposal:
            return .pauseProposal
        case .appWrites, .userWrites:
            // L'obiettivo scelto ieri sera prende il posto della 3c e della 3d (#21). Le altre
            // risposte vengono prima di lui (deciso da Daniele, 29 settembre 2026).
            if plannedGoal != nil {
                proposePlanned()
                return .appGoal
            }
            return goalStep(decision)
        }
    }

    /// La 3c con la frase del motore; se non c'è, o se la risposta è chiedere, la 3d coi suoi esempi.
    private func goalStep(_ decision: MorningDecision) -> MorningCheckInStep {
        if decision.response != .userWrites, let goal = decision.goal {
            propose(goal)
            proposesForFullDay = decision.isFullDayVariant
            return .appGoal
        }
        showExamples(decision.examples)
        return .userGoal
    }

    private func propose(_ goal: MorningEngine.Proposal) {
        proposal = goal
        proposedGoal = goal.text
        proposedPhrases.append(goal.phrase)
        shownIDs.append(goal.phrase.uuid)
        reasons += goal.why
    }

    private func showExamples(_ examples: [MorningEngine.Proposal]) {
        self.examples = examples
        shownIDs += examples.map(\.phrase.uuid)
        reasons += examples.enumerated().flatMap { index, example in
            example.why.map { "Esempio \(index + 1). " + $0 }
        }
    }

    private func proposePlanned() {
        guard let plannedGoal else { return }
        proposesPlanned = true
        proposal = nil
        proposedGoal = plannedGoal.text
        // Anche questa, se viene da una frase dell'app, entra nella traccia di stamattina.
        if let id = plannedGoal.templateID { shownIDs.append(id) }
        reasons.append("L'obiettivo scelto ieri sera prende il posto della risposta.")
    }

    #if DEBUG
    /// Pannello di test: una proposta precisa, per le tavole di schermate.
    func debugPropose(_ text: String) { proposedGoal = text }

    /// Galleria: la 3d come arriva dopo due «Dammene un altro».
    func debugAskAfterRerolls() { asksAfterRerolls = true }

    /// Galleria del pannello di test: la proposta e i due esempi che il motore darebbe a una
    /// mattina qualunque dei dati finti. Non si salva niente.
    func debugSample() {
        guard let context, let user else { return }
        let today = MorningEngine.Today(reading: StoryReader.read("Ho dormito bene, oggi ho un po' di tempo per me."),
                                        mood: .leggero, valence: 0.8, date: AppClock.shared.today, hour: 9,
                                        seed: user.id.uuidString)
        let memory = MorningMemory.read(user: user, context: context)
        proposal = MorningEngine.forced(.appWrites, today: today, memory: memory).goal
        proposedGoal = proposal?.text
        examples = MorningEngine.forced(.userWrites, today: today, memory: memory).examples
    }
    #endif

    /// «Dammene un altro» in 3c: un altro tipo, e dopo due cambi la 3d. Se la proposta era quella
    /// di ieri sera («Ne scelgo un altro»), si torna alla risposta che la giornata avrebbe avuto.
    func proposeAnother() {
        rerolls += 1
        if proposesPlanned {
            proposesPlanned = false
            plannedGoal = nil
            reasons.append("«Ne scelgo un altro»: non tiene quello di ieri sera.")
            guard let current else { return }
            step = goalStep(current)
            return
        }
        guard let today, let memory, let current else { return }
        reasons.append("«Dammene un altro».")
        switch MorningEngine.another(today, memory: memory, decision: current, proposed: proposedPhrases) {
        case .goal(let next):
            propose(next)
        case .ask(let examples, let reason):
            reasons.append(reason)
            asksAfterRerolls = true
            showExamples(examples)
            step = .userGoal
        }
    }

    // MARK: - Le strade dopo la prima risposta

    /// «Preferisco un altro obiettivo» in «Oggi c'è già»: il solito giro, al posto dell'impegno.
    func declineCommitment() {
        guard let today, let memory else { return }
        reasons.append("«Preferisco un altro obiettivo».")
        let next = MorningEngine.decide(today, memory: memory, commitmentDeclined: true)
        reasons += next.reasons
        step = answer(next)
    }

    /// «No, vado avanti» nella pausa proposta: la scala riprende da dove si era fermata.
    func declinePauseProposal() {
        guard let next = current?.ifDeclined else { return }
        reasons.append("«No, vado avanti».")
        reasons += next.reasons
        step = answer(next)
    }

    /// «Una cosa piccola» dopo un fatto grave: la cosa di cura piccolissima, nella 3c di sempre.
    func chooseSmallThing() {
        reasons.append("«Una cosa piccola».")
        guard let current else { return }
        step = goalStep(current)
    }

    /// «Dammi comunque un obiettivo» (10c): la cosa di calma piccolissima, o quello di ieri sera.
    func requestGoalAnyway() {
        askedAnyway = true
        reasons.append("«Dammi comunque un obiettivo».")
        if plannedGoal != nil {
            proposePlanned()
            step = .appGoal
            return
        }
        guard let current else { return }
        step = goalStep(current)
    }

    // MARK: - Conclusioni

    /// «Va bene, teniamolo» (3c)
    func keepProposedGoal() {
        if proposesPlanned, let plannedGoal {
            // Quello di ieri sera scritto a mano resta «scritto dalla persona».
            saveGoal(text: plannedGoal.text, mode: plannedGoal.templateID == nil ? .userWritten : .direct,
                     templateID: plannedGoal.templateID, source: .plannedLastEvening)
            return
        }
        saveGoal(text: proposedGoal, mode: .direct, templateID: proposal?.phrase.uuid, source: .appPhrase)
    }

    /// «Teniamolo» (3d)
    func keepTypedGoal() {
        saveGoal(text: typedGoal.trimmingCharacters(in: .whitespacesAndNewlines), mode: .userWritten,
                 templateID: nil, source: .typed)
    }

    /// Uno dei due esempi pronti in 3d. Resta «scritto dalla persona» (è la 3d), ma si sa da
    /// quale frase viene: preso un esempio non vuol dire averlo scritto.
    func keepSuggested(_ text: String) {
        let example = examples.first { $0.text == text }
        saveGoal(text: text, mode: .userWritten, templateID: example?.phrase.uuid, source: .example)
    }

    /// «Va bene» in «Oggi c'è già»: l'impegno è l'obiettivo del giorno, e conta per la serie.
    func acceptCommitment() {
        saveGoal(text: CommitmentView.goalText(for: commitmentName), mode: .direct, templateID: nil,
                 source: .commitment)
    }

    /// «Va bene» (10c) — la giornata resta senza obiettivo, ed è una scelta, non un fallimento.
    func acceptFullDay() {
        saveGoal(text: nil, mode: .accommodation, templateID: nil, source: nil)
    }

    /// «Ci vediamo domani» (10d), «Sì, mi prendo oggi» (pausa proposta), «Per oggi niente»
    /// (fatto grave): la serie non si muove. La Home li distingue dalla prima risposta dell'app.
    func acceptPauseDay() {
        saveGoal(text: nil, mode: .pause, templateID: nil, source: nil)
    }

    /// La rete di sicurezza (Fase 10) sulla riga di «Cosa è successo?», che viene prima del
    /// racconto. Con parole di rischio o di violenza oggi è un giorno di supporto, come se le avesse
    /// scritte nel racconto: niente mattino, niente obiettivo, e subito la pagina di supporto
    /// (deciso da Daniele, 30 settembre 2026).
    func supportIfNeeded(afterMissedDay note: String?) {
        let alarms = SafetyCheck.alarms(in: note)
        guard !alarms.isEmpty else { return }
        let decision = MorningDecision(response: .support,
                                       reasons: [SafetyCheck.reason(for: alarms, in: "nella riga del giorno saltato")])
        self.decision = decision
        reasons = decision.reasons
        step = answer(decision)
    }

    private func saveMorningStory(color: MoodColor?, valence: Double?) {
        guard let context, let user, canSubmitStory else { return }
        let text = trimmedStory

        context.insert(MoodEntry(
            userID: user.id,
            timestamp: AppClock.shared.now,
            type: .morningStory,
            // Il colore viene dal cursore (o, il primo giorno, dall'onboarding). Se è stato
            // saltato resta vuoto (nessun colore finto) e la Home usa il beige «non saprei».
            color: color,
            freeText: text,
            questionID: question.id,
            isDictated: usedDictation,
            valence: valence
        ))
        try? context.save()
    }

    private func saveGoal(text: String?, mode: GoalGenerationMode, templateID: UUID?, source: GoalSource?) {
        guard let context, let user else { return }

        // Tipo e grandezza vengono dalla frase, quando c'è una frase dietro.
        let phrase = templateID.flatMap { GoalPhrases.shared.phrase(uuid: $0) }
        let goal = DailyGoal(
            userID: user.id,
            date: AppClock.shared.today,
            goalText: text,
            category: phrase?.type,
            generationMode: mode,
            templateID: templateID
        )
        goal.size = phrase?.size
        goal.source = source
        goal.checkInTime = AppClock.shared.now
        goal.rerolls = rerolls
        goal.askedAnyway = askedAnyway
        // La prima risposta dell'app. Il giorno libero dal calendario arriva senza il motore.
        goal.outcome = decision?.response.savedOutcome ?? .pauseDay
        // In fondo al perché, la versione delle regole che l'ha deciso (non c'è un campo apposta:
        // così il database non cambia forma).
        goal.reasons = decision == nil ? ["Oggi è il giorno libero."]
            : reasons + ["Motore del mattino, versione \(MorningEngine.version)."]
        var seen: Set<UUID> = []
        goal.shownTemplateIDs = shownIDs.filter { seen.insert($0).inserted }
        context.insert(goal)
        // La giornata ha la sua risposta: l'obiettivo di ieri sera non serve più, qualunque
        // cosa sia successa (tenuto, cambiato, giornata piena, pausa).
        if user.plannedGoalDate != nil { user.clearPlannedGoal() }
        try? context.save()
        NotificationManager.refreshGoalReminder(for: user, context: context)
    }

    /// Stessi nomi dell'onboarding (2d), sempre in italiano: `Calendar.current.weekdaySymbols`
    /// seguirebbe la lingua del telefono («Sunday» su un iPhone in inglese).
    private static func weekdayName(_ calendarWeekday: Int) -> String {
        Weekday.allCases.first { $0.calendarWeekday == calendarWeekday }?.title ?? ""
    }
}
