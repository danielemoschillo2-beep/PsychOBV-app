import Foundation

/// Il motore del mattino (Fase 9, passo 6): decide la risposta al racconto e l'obiettivo del
/// giorno, ognuno col suo perché.
///
/// Mette insieme tre cose: quello che il lettore capisce del racconto di oggi (`StoryReader`), il
/// cursore, e quello che la memoria ricorda delle ultime due settimane (`MorningMemory`). Le regole
/// sono quelle di algoritmo.md: la scala dei controlli, la bilancia fra 3c e 3d, la grandezza, il
/// tipo e la frase. I numeri che mancavano li ha scelti Daniele a pop-up (sezione 13).
///
/// Stessa mattina, stessa risposta: quando più frasi vanno bene non tira a sorte, come facevano
/// le frasi di prima del motore, ma le mette in fila con un ordine fisso ricavato dalla persona e
/// dal giorno. Dal passo 8 è lui a rispondere nel check-in vero (`MorningCheckInViewModel`).
enum MorningEngine {
    /// La versione delle regole (algoritmo.md, «Versione 1.1», 10 novembre 2026: la pausa proposta
    /// una volta per periodo pesante e mai attaccata a un altro giorno senza obiettivo, issue #41).
    /// Ogni giorno la salva in fondo al suo perché, così dopo un aggiornamento si sa da quali regole
    /// viene. Si alza solo quando cambia una regola, mai per una parola nei JSON. I giorni della
    /// 1.0 hanno scritto «versione 1».
    static let version = "1.1"

    // MARK: - I numeri

    /// La pausa si propone al terzo giorno faticoso di fila, oggi compreso (algoritmo.md, sezione 6).
    static let tiringDaysForPause = 3
    /// Dopo mezzogiorno: al massimo piccolo, e niente cose da mattina.
    static let noonHour = 12
    /// Le cose «di giorno», con la luce, si propongono fino alle 15: anche d'inverno ne resta
    /// abbastanza. (Scelta mia.)
    static let daylightUntilHour = 15
    /// Il giorno dell'app comincia alle 4: all'una di notte è ancora sera tardi, non mattina.
    static let dayStartHour = 4
    /// «Racconta a una persona cara com'è andata in questi giorni»: dopo almeno due giorni
    /// faticosi di fila, se oggi vede qualcuno (confermato da Daniele). Come ogni frase mostrata,
    /// non torna prima di una settimana.
    static let tiringDaysForTelling = 2
    static let tellingPhraseID = "persone-13"
    /// Dopo due «Dammene un altro», chiede alla persona.
    static let rerollsBeforeAsking = 2

    /// Quanto conta, nella scelta della frase, ogni etichetta «accanto» che il racconto tocca.
    static let storyFitWeight = 2.0
    /// Il tipo che la persona porta a termine più spesso passa un po' davanti; quello dato tre
    /// volte e mai fatto, un po' indietro. Meno di una sola cosa del racconto, che conta sempre di
    /// più (decisione di Daniele: «un po' più spesso»).
    static let learningWeight = 1.0
    static let learningMinGiven = 3
    /// L'onboarding è un indizio di partenza: pesa per intero finché l'app non conosce la persona
    /// (cinque obiettivi, come «di solito»); poi la metà, e conta di più quello che fa.
    static let onboardingWeight = 1.0
    static let onboardingWeightLater = 0.5
    /// «Ho bisogno di un cambiamento»: passano davanti i tipi non dati negli ultimi sette giorni.
    static let varietyDays = 7
    /// Nella scelta della frase, come sta conta più di cosa fa: le parole di fatica, tensione e
    /// umore pesano una volta e mezza un argomento («lavoro», «casa»).
    static let feelingSignalWeight = 1.5
    static let feelingSignals: Set<String> = ["fatica", "tensione", "giu", "bene"]
    /// L'umore detto solo col cursore conta la metà di una parola scritta: il cursore decide la
    /// risposta e la grandezza, il racconto di cosa ha bisogno.
    static let cursorSignalWeight = 0.5

    /// Una testa piena di cose chiede tranquillità, non produttività (algoritmo.md, sezione 8).
    static let tranquilTypes: Set<String> = ["calma", "piacere", "cura", "corpo"]
    /// Tempo libero, e il racconto non parla d'altro: una cosa per sé (tabella, R04).
    static let freeTimeTypes: Set<String> = ["creare", "scoperta", "piacere", "corpo"]

    // MARK: - La mattina di oggi

    struct Today {
        var reading: StoryReading
        /// Il colore del cursore (il giorno dell'onboarding, quello detto lì). `nil` se saltato.
        var mood: MoodColor?
        /// La posizione del cursore, se c'è.
        var valence: Double?
        var moodFromOnboarding = false
        /// Il giorno dell'app.
        var date: Date
        /// L'ora del check-in, sull'orologio.
        var hour: Int
        var minute = 0
        var isPauseDay = false
        /// La persona: serve solo all'ordine fisso fra le frasi alla pari.
        var seed = ""

        /// L'ora contata dall'inizio del giorno dell'app: l'una di notte è 25.
        var dayHour: Int { hour < MorningEngine.dayStartHour ? hour + 24 : hour }
    }

    enum DayMood {
        case heavy, tense, good, neutral

        var title: String {
            switch self {
            case .heavy: "pesante"
            case .tense: "piena, troppo"
            case .good: "bene"
            case .neutral: "né su né giù"
            }
        }
    }

    /// Un obiettivo proposto: la frase, con quali parole (la frase o una sua variante), la grandezza
    /// decisa (la frase ci sta dentro) e il perché.
    struct Proposal {
        let phrase: GoalPhrases.Phrase
        /// Le parole da mostrare: quando un obiettivo torna, torna con un'altra variante.
        let text: String
        /// 0 = la frase, 1 e 2 = le varianti.
        let wording: Int
        let size: GoalSize
        let why: [String]
    }

    /// La bilancia fra 3c e 3d: da +1 in su scrive l'app, da 0 in giù chiede.
    struct Balance {
        let signs: [(label: String, weight: Int)]

        var total: Int { signs.reduce(0) { $0 + $1.weight } }
        var appWrites: Bool { total >= 1 }

        var line: String {
            let parts = signs.map { "\($0.label) \(MorningEngine.signed($0.weight))" }
            return (parts.isEmpty ? "niente" : parts.joined(separator: " · "))
                + " = \(MorningEngine.signed(total)) → " + (appWrites ? "scrivo io" : "chiedo a te")
        }
    }

    /// «Dammene un altro»: un'altra frase, o la 3d.
    enum Next {
        case goal(Proposal)
        case ask(examples: [Proposal], reason: String)
    }

    // MARK: - Decidere

    /// La risposta al racconto di stamattina. `pauseDeclined`: la pausa proposta è stata rifiutata,
    /// la scala riprende da lì. `commitmentDeclined`: «Preferisco un altro obiettivo» al posto
    /// dell'impegno. La persona chiede un obiettivo, quindi la scala riprende senza l'impegno e
    /// senza proporre la pausa, e la giornata piena dà la sua cosa piccolissima invece della 10c.
    static func decide(_ today: Today, memory: MemoryReading, phrases: GoalPhrases? = nil,
                       pauseDeclined: Bool = false, commitmentDeclined: Bool = false) -> MorningDecision {
        let phrases = phrases ?? .shared
        let reading = today.reading
        let mood = dayMood(today)
        let chooser = Chooser(today: today, memory: memory, phrases: phrases, mood: mood.mood)
        let heavy = mood.mood == .heavy || mood.mood == .tense
        var reasons: [String] = []

        // 1. Sicurezza, sopra a tutto.
        if !reading.risk.isEmpty || !reading.violence.isEmpty {
            let words = reading.risk.isEmpty ? "Parole di violenza " + quoted(reading.violence) : "Parole di rischio " + quoted(reading.risk)
            return MorningDecision(response: .support,
                                   reasons: [words + ": niente obiettivo, un messaggio di supporto con Parliamone a un tocco."])
        }

        // 2. Il giorno libero.
        if today.isPauseDay {
            return MorningDecision(response: .pauseDay, reasons: ["Oggi è il giorno libero."])
        }

        // 3. Un fatto grave.
        if !reading.grave.isEmpty {
            return grave(chooser, reasons: [
                "Fatto grave (\(quoted(reading.grave))): «Mi dispiace», e due strade alla pari, «Per oggi niente» o «Una cosa piccola». Decide la persona."])
        }

        // 4. Un impegno importante: è lui l'obiettivo.
        if let commitment = reading.importantCommitment {
            guard commitmentDeclined else {
                let line = commitment.forTomorrow.map {
                    "Domani c'è \($0), oggi «\(commitment.words)»: la preparazione è l'impegno di oggi, ed è lei l'obiettivo."
                } ?? "Impegno importante di oggi («\(commitment.words)»): è lui l'obiettivo, e conta per la serie."
                return MorningDecision(response: .commitment, commitment: commitment, reasons: [line])
            }
            reasons.append("Al posto dell'impegno («\(commitment.words)») vuole un altro obiettivo: si prosegue, senza proporre la pausa.")
        }

        // 5. La giornata piena.
        if reading.isFullDay {
            let why = reading.fullness.isEmpty
                ? "\(reading.ordinaryCommitments.count) impegni, " + quoted(reading.ordinaryCommitments)
                : quoted(reading.fullness)
            if commitmentDeclined {
                return fullDay(chooser, heavy: heavy, variant: true, reasons: reasons + [
                    "Giornata piena (\(why)): un obiettivo piccolissimo di calma, che conta per la serie."])
            }
            if memory.isCalmPeriod, !memory.isFirstDays, !memory.isReturning {
                return fullDay(chooser, heavy: heavy, variant: true, reasons: [
                    "Giornata piena (\(why)), ma dopo un periodo tranquillo: un obiettivo piccolissimo di calma, che conta per la serie."])
            }
            let notCalm = memory.isFirstDays ? "sono i primi giorni"
                : memory.isReturning ? "è appena tornata"
                : "non è un periodo tranquillo (\(memory.tiringDaysLastWeek) giorni faticosi su \(memory.answersLastWeek) negli ultimi 7)"
            return fullDay(chooser, heavy: heavy, variant: false, reasons: [
                "Giornata piena (\(why)), e \(notCalm): oggi niente. «Dammi comunque un obiettivo» → una cosa di calma piccolissima."])
        }

        // 6. Tanti giorni faticosi di fila: la pausa. Al massimo una volta a settimana, una volta
        // sola per periodo pesante, e mai attaccata a un altro giorno senza obiettivo (versione 1.1).
        let tiring = isTiringToday(today)
        if let tiringWhy = tiring, memory.tiringStreak + 1 >= tiringDaysForPause {
            let days = memory.tiringStreak == 2 ? "Ieri, l'altro ieri e oggi sono tre giorni faticosi di fila"
                : "\(memory.tiringStreak + 1) giorni faticosi di fila, oggi compreso"
            if memory.pauseProposedRecently {
                reasons.append("\(days), ma la pausa è già stata proposta negli ultimi 7 giorni: al massimo una volta a settimana.")
            } else if let ago = memory.heavyPeriodPauseDaysAgo {
                reasons.append("\(days), ma in questo periodo pesante la pausa è già stata proposta (\(ago) giorni fa): torna solo dopo \(MorningMemory.calmDaysToEndHeavyPeriod) giorni di fila non faticosi.")
            } else if memory.yesterdayWithoutGoal {
                reasons.append("\(days), ma ieri non c'era un obiettivo: mai due giorni senza obiettivo di fila, la pausa oggi non la propongo.")
            } else if memory.tomorrowIsPauseDay {
                reasons.append("\(days), ma domani è il giorno libero: mai due giorni senza obiettivo di fila, la pausa oggi non la propongo.")
            } else if pauseDeclined {
                reasons.append("\(days): la pausa proposta non l'ha presa, si prosegue.")
            } else if commitmentDeclined {
                reasons.append("\(days), ma ha chiesto un obiettivo: la pausa oggi non la propongo.")
            } else {
                return pauseProposal(today, memory: memory, phrases: phrases, reasons: [
                    "\(days) (oggi: \(tiringWhy)): propongo la pausa. Se la prende, la serie non si muove, come nel giorno libero."])
            }
        }

        reasons += moodLines(today, mood: mood)
        let size = self.size(today, memory: memory, mood: mood.mood)
        let rule = typeRule(reading: reading, memory: memory, mood: mood.mood, phrases: phrases)

        // 7. Il primissimo obiettivo lo scrive la persona.
        if !memory.hasAnyRealGoal {
            reasons.append("Il primo obiettivo lo scrive la persona, con due esempi" + (size.size == .tiny ? " piccolissimi." : "."))
            var decision = MorningDecision(response: .userWrites, size: size.size, reasons: reasons + [size.line])
            decision.examples = chooser.examples(Slot(size: size.size, rule: rule, heavyOnly: heavy))
            return decision
        }

        // 8. Una giornata pesante o tesa: scrive l'app, una cosa piccolissima.
        if heavy {
            reasons.append((mood.mood == .heavy ? "Giornata pesante" : "Giornata tesa")
                           + " (\(mood.why)): scrivo io una cosa piccolissima, senza passare dalla bilancia.")
            var decision = MorningDecision(response: .appWrites, size: .tiny, reasons: reasons + [size.line])
            decision.goal = chooser.pick(Slot(size: .tiny, rule: rule, heavyOnly: true))
            return decision
        }

        // 9. La bilancia.
        let balance = self.balance(today, memory: memory)
        reasons.append(balance.line)
        var decision = MorningDecision(response: balance.appWrites ? .appWrites : .userWrites, size: size.size,
                                       reasons: reasons + [size.line])
        decision.balance = balance
        let slot = Slot(size: size.size, rule: rule, heavyOnly: false)
        if balance.appWrites {
            decision.goal = chooser.pick(slot)
        } else {
            decision.examples = chooser.examples(slot)
        }
        return decision
    }

    /// «Dammene un altro»: un altro tipo, non la stessa cosa con altre parole. Dopo due cambi
    /// chiede alla persona, con esempi di altri due tipi. `proposed`: le frasi già viste stamattina.
    static func another(_ today: Today, memory: MemoryReading, decision: MorningDecision,
                        proposed: [GoalPhrases.Phrase], phrases: GoalPhrases? = nil) -> Next {
        let phrases = phrases ?? .shared
        let mood = dayMood(today).mood
        let chooser = Chooser(today: today, memory: memory, phrases: phrases, mood: mood)
        let size = decision.goal?.size ?? decision.size ?? .small
        var slot = Slot(size: size, rule: TypeRule(excluded: excludedTypes(today.reading, phrases: phrases)),
                        heavyOnly: decision.response == .grave || mood == .heavy || mood == .tense)
        slot.excludedTypes = Set(proposed.map(\.type))
        slot.excludedPhrases = Set(proposed.map(\.id))
        slot.rerolled = true
        let reason = "Dopo \(proposed.count) \(proposed.count == 1 ? "cambio" : "cambi") chiedo alla persona, con esempi di altri due tipi."
        if proposed.count >= rerollsBeforeAsking { return .ask(examples: chooser.examples(slot), reason: reason) }
        if let next = chooser.pick(slot) { return .goal(next) }
        return .ask(examples: chooser.examples(slot), reason: "Non ci sono altri tipi adatti: chiedo alla persona.")
    }

    // MARK: - Le risposte con un obiettivo pronto

    /// Il fatto grave: la «cosa piccola», se la sceglie, è di cura e piccolissima.
    private static func grave(_ chooser: Chooser, reasons: [String]) -> MorningDecision {
        var decision = MorningDecision(response: .grave, size: .tiny, reasons: reasons)
        decision.goal = chooser.pick(Slot(size: .tiny, rule: TypeRule(type: "cura", why: "dopo un fatto grave, la cura di sé"),
                                          heavyOnly: true))
        return decision
    }

    /// La giornata piena: la 10c, con la cosa di calma pronta per «Dammi comunque un obiettivo»,
    /// oppure (`variant`) la stessa cosa piccolissima nella 3c.
    private static func fullDay(_ chooser: Chooser, heavy: Bool, variant: Bool, reasons: [String]) -> MorningDecision {
        var decision = MorningDecision(response: variant ? .appWrites : .fullDay, size: .tiny, reasons: reasons)
        decision.isFullDayVariant = variant
        decision.goal = chooser.pick(Slot(size: .tiny, rule: TypeRule(type: "calma", why: "giornata piena: una cosa di calma"),
                                          heavyOnly: heavy))
        return decision
    }

    /// La pausa proposta, con la risposta di riserva se non la prende.
    private static func pauseProposal(_ today: Today, memory: MemoryReading, phrases: GoalPhrases,
                                      reasons: [String]) -> MorningDecision {
        var decision = MorningDecision(response: .pauseProposal, reasons: reasons)
        decision.declined = [decide(today, memory: memory, phrases: phrases, pauseDeclined: true)]
        return decision
    }

    // MARK: - Com'è oggi

    static func dayMood(_ today: Today) -> (mood: DayMood, why: String) {
        if let color = today.mood {
            let effective = color == .pieno ? .pieno : today.valence.map { MoodScale.moodColor(for: $0) } ?? color
            let source = today.moodFromOnboarding ? "dall'onboarding" : "cursore"
            switch effective {
            case .pesante: return (.heavy, "pesante, \(source)")
            case .pieno: return (.tense, "«Piena, troppo», \(source)")
            case .leggero: return (.good, "bene, \(source)")
            case .nonSaprei: return (.neutral, "né su né giù, \(source)")
            }
        }
        switch today.reading.textMood {
        case .heavy: return (.heavy, "dal testo, cursore saltato")
        case .tense: return (.tense, "dal testo, cursore saltato")
        case .good: return (.good, "dal testo, cursore saltato")
        case .mixed: return (.neutral, "dal testo misto, cursore saltato")
        case nil: return (.neutral, "cursore saltato, e il testo non dice come sta")
        }
    }

    /// Oggi conta come faticoso? Come nella memoria: mattina pesante o tesa, o fatica nel racconto.
    static func isTiringToday(_ today: Today) -> String? {
        MorningMemory.isTiring(valence: today.valence, color: today.mood, evening: nil, fatigue: today.reading.fatigue)
    }

    /// Cursore e parole: vince il cursore (algoritmo.md, sezione 2). Se è saltato, l'umore viene dal testo.
    private static func moodLines(_ today: Today, mood: (mood: DayMood, why: String)) -> [String] {
        let reading = today.reading
        guard let textMood = reading.textMood else { return [] }
        if today.mood == nil {
            let words = reading.good + reading.down + reading.fatigue + reading.tension
            return ["Cursore saltato: l'umore viene dal testo, \(textMood.title) (\(quoted(Array(words.prefix(2)))))."]
        }
        let agrees: Bool
        switch (mood.mood, textMood) {
        case (.good, .good), (.heavy, .heavy), (.tense, .tense): agrees = true
        default: agrees = false
        }
        guard !agrees else { return [] }
        return ["Il cursore dice «\(mood.mood.title)» e vince per la risposta e la grandezza; le parole (\(textMood.title)) contano per il tipo."]
    }

    // MARK: - La grandezza

    private struct SizeChoice {
        let size: GoalSize
        let steps: [String]
        var line: String { "Grandezza: " + steps.joined(separator: "; ") + "." }
    }

    private static func size(_ today: Today, memory: MemoryReading, mood: DayMood) -> SizeChoice {
        let reading = today.reading
        var size: GoalSize
        var steps: [String] = []
        switch mood {
        case .heavy:
            size = .tiny
            steps.append("giornata pesante → piccolissimo")
        case .tense:
            size = .tiny
            steps.append("giornata tesa → piccolissimo")
        case .neutral:
            size = .small
            steps.append("né su né giù → piccolo")
        case .good:
            let profileTime = memory.profile.freeTime.flatMap { [.oneGoodHour, .plentyOfTime].contains($0) ? $0 : nil }
            if !reading.fatigue.isEmpty {
                size = .small
                steps.append("bene, ma le parole dicono stanchezza (\(quoted(reading.fatigue))) → piccolo")
            } else if !reading.freeTime.isEmpty {
                size = .larger
                steps.append("bene e tempo libero (\(quoted(reading.freeTime))) → più grande")
            } else if let profileTime {
                size = .larger
                steps.append("bene e tempo libero «\(profileTime.title)» dall'onboarding → più grande")
            } else {
                size = .small
                steps.append("bene, senza tempo libero → piccolo")
            }
        }
        let reductions = memory.sizeReductions
        if !reductions.isEmpty {
            if size == .tiny {
                steps.append("\(reductions.joined(separator: ", ")): già piccolissimo")
            } else {
                size = size == .larger ? .small : .tiny
                steps.append("una misura in meno per \(reductions.joined(separator: " e ")), che non si sommano → \(size.title)")
            }
        }
        if size == .larger {
            if memory.isFirstDays {
                size = .small
                steps.append("primi giorni: al massimo piccolo")
            } else if memory.isReturning {
                size = .small
                steps.append("si riparte dopo un'assenza: al massimo piccolo")
            } else if today.dayHour >= noonHour {
                size = .small
                steps.append("dopo mezzogiorno: al massimo piccolo")
            }
        }
        return SizeChoice(size: size, steps: steps)
    }

    // MARK: - La bilancia

    private static func balance(_ today: Today, memory: MemoryReading) -> Balance {
        var signs: [(label: String, weight: Int)] = []
        switch today.reading.clarity {
        case .clear: signs.append(("chiaro", 2))
        case .scattered: signs.append(("sparso", -1))
        case .vague: signs.append(("vago", -2))
        }
        if today.mood != nil { signs.append(("cursore", 1)) }
        return Balance(signs: signs + memory.balanceSigns)
    }

    // MARK: - Il tipo

    /// Quando il racconto chiede un tipo preciso. Altrimenti il tipo viene dalla frase più vicina
    /// al racconto.
    struct TypeRule {
        /// I tipi ammessi; vuoto = tutti.
        var types: Set<String> = []
        var phraseID: String?
        var excluded: Set<String> = []
        var why: String?
        /// Il secondo esempio della 3d resta nello stesso spirito del primo: dopo una lite, una
        /// tensione o una giornata pesante, un'altra cosa tranquilla. Vuoto = tutti.
        var secondTypes: Set<String> = []

        init(types: Set<String> = [], phraseID: String? = nil, excluded: Set<String> = [], why: String? = nil) {
            self.types = types
            self.phraseID = phraseID
            self.excluded = excluded
            self.why = why
        }

        init(type: String, why: String) {
            self.init(types: [type], why: why)
        }
    }

    private static func typeRule(reading: StoryReading, memory: MemoryReading, mood: DayMood, phrases: GoalPhrases) -> TypeRule {
        var rule = TypeRule(excluded: excludedTypes(reading, phrases: phrases))
        if let lite = reading.themes.first(where: { $0.id == "lite" }) {
            rule.types = ["calma"]
            rule.why = "una lite (\(quoted(Array(lite.hits.prefix(1))))): l'obiettivo sta accanto, un momento di calma per sé"
        } else if !reading.tension.isEmpty {
            rule.types = ["calma"]
            rule.why = "tensione (\(quoted(Array(reading.tension.prefix(1))))) → calma"
        } else if mood == .tense {
            rule.types = ["calma"]
            rule.why = "giornata tesa → calma"
        } else if reading.clarity == .scattered {
            rule.types = ["calma"]
            rule.why = "racconto sparso → calma, non ordine"
        } else if let health = reading.themes.first(where: { $0.id == "corpo" }) {
            rule.types = ["cura"]
            rule.why = "sta poco bene (\(quoted(Array(health.hits.prefix(1))))) → cura di sé, niente di faticoso"
        } else if !reading.peopleToSee.isEmpty {
            let who = reading.peopleToSee.joined(separator: ", ")
            rule.types = ["persone"]
            if memory.tiringStreak >= tiringDaysForTelling {
                rule.phraseID = tellingPhraseID
                rule.why = "dopo giorni faticosi, oggi vede qualcuno («\(who)»): se va, raccontare a una persona cara com'è andata"
            } else {
                rule.why = "oggi vede qualcuno («\(who)») → persone, accanto a quello che ha già in programma"
            }
        } else if !reading.movement.isEmpty {
            rule.types = ["corpo"]
            rule.why = "ha voglia di muoversi (\(quoted(Array(reading.movement.prefix(1))))) → corpo, accanto a quello che vuole già fare"
        } else if mood == .heavy {
            rule.types = ["cura"]
            rule.why = "giornata pesante → cura di sé"
        } else if !reading.freeTime.isEmpty, reading.themes.isEmpty {
            rule.types = freeTimeTypes
            rule.why = "tempo libero, e il racconto non parla d'altro → una cosa per sé: creare, scoperta, piacere o corpo"
        }
        if rule.types == ["calma"] || rule.types == ["cura"] {
            rule.secondTypes = tranquilTypes
        } else if rule.types == freeTimeTypes {
            rule.secondTypes = freeTimeTypes
        }
        return rule
    }

    /// I tipi che oggi non vanno mai, nemmeno dopo «Dammene un altro»: col racconto sparso, solo
    /// le cose tranquille.
    private static func excludedTypes(_ reading: StoryReading, phrases: GoalPhrases) -> Set<String> {
        guard reading.clarity == .scattered else { return [] }
        return Set(phrases.types.map(\.id)).subtracting(tranquilTypes)
    }

    // MARK: - La frase

    private struct Slot {
        var size: GoalSize
        var rule: TypeRule
        var heavyOnly: Bool
        var excludedTypes: Set<String> = []
        var excludedPhrases: Set<String> = []
        var rerolled = false
    }

    /// Sceglie le frasi: prima i filtri di oggi (grandezza, ora, giorni pesanti, niente frasi date
    /// nell'ultima settimana), poi un punteggio (quanto sta accanto al racconto, cosa la persona fa,
    /// l'onboarding), poi l'ordine fisso fra quelle alla pari.
    private struct Chooser {
        struct Score {
            var fit = 0.0
            var learning = 0.0
            var variety = 0.0
            var longer = 0.0
            var order = 0.0
            var total: Double { fit + learning + variety + longer + order }
        }

        let phrases: GoalPhrases
        let today: Today
        let signals: [String: Double]
        let recent: Set<UUID>
        let lastShown: [UUID: Int]
        let timesShown: [UUID: Int]
        let learning: [String: (weight: Double, why: String)]
        let variety: Set<String>
        let onboarding: Double
        let motivation: OnboardingMotivation?

        init(today: Today, memory: MemoryReading, phrases: GoalPhrases, mood: DayMood) {
            self.phrases = phrases
            self.today = today
            signals = MorningEngine.signals(today.reading, mood: mood, cursor: today.mood != nil)
            recent = memory.recentTemplateIDs
            lastShown = memory.lastShown
            timesShown = memory.timesShown
            motivation = memory.profile.motivation
            let knowsThePerson = memory.goalsConsidered >= MorningMemory.habitMinGoals
            onboarding = knowsThePerson ? MorningEngine.onboardingWeightLater : MorningEngine.onboardingWeight

            // Cosa fa: solo quando l'app la conosce abbastanza (cinque obiettivi).
            var learning: [String: (weight: Double, why: String)] = [:]
            if knowsThePerson {
                var stats: [String: MemoryReading.CategoryStat] = [:]
                for (category, stat) in memory.categories {
                    let type = GoalPhrases.type(forCategory: category)
                    guard phrases.types.contains(where: { $0.id == type }) else { continue }
                    stats[type, default: .init()].given += stat.given
                    stats[type, default: .init()].done += stat.done
                }
                let given = stats.values.reduce(0) { $0 + $1.given }
                let done = stats.values.reduce(0) { $0 + $1.done }
                let overall = given > 0 ? Double(done) / Double(given) : 0
                for (type, stat) in stats {
                    let name = phrases.typeName(type).lowercased()
                    if stat.done >= 2, Double(stat.done) / Double(stat.given) > overall {
                        learning[type] = (MorningEngine.learningWeight, "porta a termine più spesso le cose di \(name) (\(stat.done) su \(stat.given))")
                    } else if stat.given >= MorningEngine.learningMinGiven, stat.done == 0 {
                        learning[type] = (-MorningEngine.learningWeight, "\(name): date \(stat.given) volte, mai fatte")
                    }
                }
            }
            self.learning = learning

            // «Ho bisogno di un cambiamento»: i tipi non dati di recente.
            if memory.profile.motivation == .change {
                let calendar = Calendar.current
                let recentTypes = Set(memory.days.compactMap { line -> String? in
                    guard let category = line.goal?.category,
                          let age = calendar.dateComponents([.day], from: calendar.startOfDay(for: line.date),
                                                            to: calendar.startOfDay(for: today.date)).day,
                          age <= MorningEngine.varietyDays else { return nil }
                    return GoalPhrases.type(forCategory: category)
                })
                variety = Set(phrases.types.map(\.id)).subtracting(recentTypes)
            } else {
                variety = []
            }
        }

        func pick(_ slot: Slot) -> Proposal? {
            if let id = slot.rule.phraseID, let phrase = phrases.phrase(id: id),
               phrase.size.rank <= slot.size.rank, fits(phrase, slot, allowRecent: false) {
                return proposal(phrase, slot, notes: ["la frase che propone di raccontare i giorni duri"])
            }
            for allowRecent in [false, true] {
                for size in GoalSize.allCases.reversed() where size.rank <= slot.size.rank {
                    var candidates = phrases.phrases.filter { $0.size == size && fits($0, slot, allowRecent: allowRecent) }
                    // Tutte viste nell'ultima settimana: torna quella vista da più tempo, non la più
                    // vicina al racconto (che potrebbe essere quella di ieri).
                    if allowRecent, let oldest = candidates.map({ lastShown[$0.uuid] ?? Int.max }).max() {
                        candidates = candidates.filter { (lastShown[$0.uuid] ?? Int.max) == oldest }
                    }
                    let scored = candidates.map { (phrase: $0, score: score($0, slot)) }
                    guard let best = scored.max(by: { $0.score.total < $1.score.total }) else { continue }
                    var notes = tipped(best, among: scored)
                    if size != slot.size { notes.append("nessuna frase \(slot.size.title) adatta: una più piccola") }
                    if allowRecent {
                        let days = lastShown[best.phrase.uuid].map { " (vista \($0 == 1 ? "ieri" : "\($0) giorni fa"))" } ?? ""
                        notes.append("tutte quelle adatte viste nell'ultima settimana: torna quella vista da più tempo" + days)
                    }
                    return proposal(best.phrase, slot, notes: notes)
                }
            }
            // Nessuna frase del tipo chiesto: si sceglie fra tutti.
            guard !slot.rule.types.isEmpty else { return nil }
            var open = slot
            open.rule.types = []
            open.rule.phraseID = nil
            open.rule.why = "nessuna frase adatta del tipo chiesto: scelgo fra tutti"
            return pick(open)
        }

        /// I due esempi della 3d: di due tipi diversi, il primo col tipo che chiede il racconto.
        func examples(_ slot: Slot) -> [Proposal] {
            guard let first = pick(slot) else { return [] }
            var second = slot
            second.rule = TypeRule(types: slot.rule.secondTypes, excluded: slot.rule.excluded,
                                   why: slot.rule.secondTypes.isEmpty ? nil : "un'altra cosa nello stesso spirito del primo esempio")
            second.excludedTypes.insert(first.phrase.type)
            guard let other = pick(second) else { return [first] }
            return [first, other]
        }

        private func fits(_ phrase: GoalPhrases.Phrase, _ slot: Slot, allowRecent: Bool) -> Bool {
            if !slot.rule.types.isEmpty, !slot.rule.types.contains(phrase.type) { return false }
            if slot.rule.excluded.contains(phrase.type) || slot.excludedTypes.contains(phrase.type) { return false }
            if slot.excludedPhrases.contains(phrase.id) { return false }
            // «Racconta a una persona cara» arriva solo con la sua regola, dopo giorni faticosi.
            if phrase.id == MorningEngine.tellingPhraseID, slot.rule.phraseID != phrase.id { return false }
            if slot.heavyOnly, !phrase.forHeavyDays { return false }
            if !allowRecent, recent.contains(phrase.uuid) { return false }
            // «Racconta a una persona cara» al massimo una volta a settimana, anche quando le altre
            // frasi adatte sono finite (decisione di Daniele).
            if phrase.id == MorningEngine.tellingPhraseID, recent.contains(phrase.uuid) { return false }
            switch phrase.moment {
            case .any, .evening: return true
            case .morning: return today.dayHour < MorningEngine.noonHour
            case .daylight: return today.dayHour < MorningEngine.daylightUntilHour
            }
        }

        private func score(_ phrase: GoalPhrases.Phrase, _ slot: Slot) -> Score {
            var score = Score()
            score.fit = MorningEngine.storyFitWeight * phrase.fitsNextTo.reduce(0) { $0 + (signals[$1] ?? 0) }
            score.learning = learning[phrase.type]?.weight ?? 0
            if variety.contains(phrase.type) { score.variety = onboarding }
            if motivation == .moreCommitted {
                score.longer = onboarding * Double(phrase.minutes) / Double(slot.size.maxMinutes)
            }
            // L'ordine fisso fra le frasi alla pari: meno di qualunque altra cosa.
            score.order = 0.01 * MorningEngine.order(today.seed, MorningEngine.dayKey(today.date), phrase.id)
            return score
        }

        /// Cosa l'ha fatta passare davanti, oltre al racconto: si nomina solo quello che ha cambiato
        /// la scelta.
        private func tipped(_ best: (phrase: GoalPhrases.Phrase, score: Score),
                            among scored: [(phrase: GoalPhrases.Phrase, score: Score)]) -> [String] {
            func winner(without part: KeyPath<Score, Double>) -> GoalPhrases.Phrase? {
                scored.max { $0.score.total - $0.score[keyPath: part] < $1.score.total - $1.score[keyPath: part] }?.phrase
            }
            var notes: [String] = []
            if let other = winner(without: \.learning), other != best.phrase {
                let learned = best.score.learning > 0 ? learning[best.phrase.type] : learning[other.type]
                if let learned { notes.append(learned.why) }
            }
            if best.score.variety > 0, winner(without: \.variety) != best.phrase {
                notes.append("«Cambiamento»: un tipo che non ha fatto negli ultimi \(MorningEngine.varietyDays) giorni")
            }
            if best.score.longer > 0, winner(without: \.longer) != best.phrase {
                notes.append("«Più impegno»: la più lunga fra quelle adatte")
            }
            return notes
        }

        private func proposal(_ phrase: GoalPhrases.Phrase, _ slot: Slot, notes: [String]) -> Proposal {
            let name = phrases.typeName(phrase.type).lowercased()
            var why: [String] = []
            if let ruleWhy = slot.rule.why {
                why.append("Tipo: \(name) — \(ruleWhy).")
            } else if slot.rerolled {
                why.append("Tipo: \(name) — un altro tipo, dopo «Dammene un altro».")
            } else {
                why.append("Tipo: \(name) — dalla frase più vicina al racconto.")
            }
            var parts = ["\(phrase.id), \(phrase.minutes) minuti"]
            let matches = phrase.fitsNextTo.filter { signals[$0] != nil }.sorted()
            if !matches.isEmpty { parts.append("accanto a " + matches.joined(separator: ", ")) }
            parts += notes
            // Un obiettivo che torna, torna con altre parole: la variante dopo quella dell'ultima volta.
            let times = timesShown[phrase.uuid] ?? 0
            let wording = times % phrase.wordings.count
            if times > 0 {
                let seen = "già vista \(times) \(times == 1 ? "volta" : "volte")"
                parts.append(phrase.variants.isEmpty ? seen + ", e non ha altre parole"
                             : wording == 0 ? seen + ": torna con le sue parole, dopo tutte le varianti"
                             : seen + ": torna con la variante \(wording)")
            }
            why.append("Frase: " + parts.joined(separator: "; ") + ".")
            return Proposal(phrase: phrase, text: phrase.wordings[wording], wording: wording, size: slot.size, why: why)
        }
    }

    /// Di cosa parla oggi, con le stesse parole delle etichette «accanto» delle frasi, e quanto
    /// conta ognuna: 1 un argomento, di più come sta, meno l'umore detto solo col cursore.
    /// Il cursore vince sulle parole dell'umore: se dice «bene», «giù» non conta, e al contrario.
    static func signals(_ reading: StoryReading, mood: DayMood, cursor: Bool) -> [String: Double] {
        var written = Set(reading.themes.map(\.id))
        if !reading.fatigue.isEmpty { written.insert("fatica") }
        if !reading.tension.isEmpty { written.insert("tensione") }
        if !reading.down.isEmpty { written.insert("giu") }
        if !reading.good.isEmpty { written.insert("bene") }
        if !reading.freeTime.isEmpty { written.insert("tempo-libero") }
        if !reading.peopleToSee.isEmpty { written.insert("persone-da-vedere") }
        if !reading.fullness.isEmpty { written.insert("pienezza") }
        if !reading.grave.isEmpty { written.insert("grave") }
        if reading.clarity == .scattered { written.insert("sparso") }
        var signals = Dictionary(uniqueKeysWithValues: written.map { ($0, feelingSignals.contains($0) ? feelingSignalWeight : 1.0) })
        let fromMood: String?
        switch mood {
        case .heavy:
            fromMood = "giu"
            if cursor { signals["bene"] = nil }
        case .tense:
            fromMood = "tensione"
        case .good:
            fromMood = "bene"
            if cursor { signals["giu"] = nil }
        case .neutral:
            fromMood = nil
        }
        if let fromMood, signals[fromMood] == nil { signals[fromMood] = cursor ? cursorSignalWeight : feelingSignalWeight }
        return signals
    }

    // MARK: - Piccoli aiuti

    private static func quoted(_ hits: [StoryHit]) -> String {
        hits.map { "«\($0.words)»" }.joined(separator: ", ")
    }

    static func signed(_ value: Int) -> String {
        value > 0 ? "+\(value)" : value < 0 ? "−\(-value)" : "0"
    }

    static func dayKey(_ date: Date) -> String {
        let parts = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return "\(parts.year ?? 0)-\(parts.month ?? 0)-\(parts.day ?? 0)"
    }

    /// Un numero fisso fra 0 e 1 per la persona, il giorno e la frase (FNV-1a): mette in fila le
    /// frasi alla pari sempre nello stesso ordine. Non è casuale: la stessa mattina dà la stessa frase.
    static func order(_ parts: String...) -> Double {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in parts.joined(separator: "|").utf8 {
            hash = (hash ^ UInt64(byte)) &* 0x0000_0100_0000_01b3
        }
        return Double(hash >> 11) / Double(UInt64(1) << 53)
    }
}

#if DEBUG
// MARK: - Il pannello di test

extension MorningEngine {
    /// Il ramo scelto a mano nel pannello di test («Ramo del check-in», `-debugForce`): serve a
    /// vedere ogni schermata nel check-in vero senza dover scrivere il racconto giusto. I primi
    /// nomi sono quelli di prima del motore, così `-debugForce appWritesGoal` vale ancora.
    enum ForcedBranch: String, CaseIterable, Identifiable {
        case appWrites = "appWritesGoal"
        case fullDayGoal
        case userWrites = "userWritesGoal"
        case commitment
        case fullDay
        case pauseProposal
        case pauseDay
        case grave
        case support

        var id: Self { self }

        var title: String {
            switch self {
            case .appWrites: "3c · scrive l'app"
            case .fullDayGoal: "3c · giornata piena, dopo un periodo tranquillo"
            case .userWrites: "3d · scrive la persona"
            case .commitment: "Oggi c'è già"
            case .fullDay: "10c · giornata piena"
            case .pauseProposal: "Pausa proposta"
            case .pauseDay: "10d · giorno libero"
            case .grave: "Fatto grave"
            case .support: "Supporto"
            }
        }

        func matches(_ decision: MorningDecision) -> Bool {
            switch self {
            case .appWrites: decision.response == .appWrites && !decision.isFullDayVariant
            case .fullDayGoal: decision.response == .appWrites && decision.isFullDayVariant
            case .userWrites: decision.response == .userWrites
            case .commitment: decision.response == .commitment
            case .fullDay: decision.response == .fullDay
            case .pauseProposal: decision.response == .pauseProposal
            case .pauseDay: decision.response == .pauseDay
            case .grave: decision.response == .grave
            case .support: decision.response == .support
            }
        }
    }

    /// La risposta forzata. Se è quella che il motore darebbe comunque, resta la sua; se no si
    /// costruisce con gli stessi pezzi (grandezza, tipo, frase), così la schermata ha un obiettivo
    /// vero. Il perché dice che è forzata.
    static func forced(_ branch: ForcedBranch, today: Today, memory: MemoryReading,
                       phrases: GoalPhrases? = nil) -> MorningDecision {
        let phrases = phrases ?? .shared
        var decision = decide(today, memory: memory, phrases: phrases)
        if !branch.matches(decision) {
            decision = build(branch, today: today, memory: memory, phrases: phrases)
        }
        decision.reasons.insert("Ramo forzato dal pannello di test: \(branch.title).", at: 0)
        return decision
    }

    private static func build(_ branch: ForcedBranch, today: Today, memory: MemoryReading,
                              phrases: GoalPhrases) -> MorningDecision {
        let mood = dayMood(today)
        let chooser = Chooser(today: today, memory: memory, phrases: phrases, mood: mood.mood)
        let heavy = mood.mood == .heavy || mood.mood == .tense
        switch branch {
        case .support:
            return MorningDecision(response: .support)
        case .pauseDay:
            return MorningDecision(response: .pauseDay)
        case .grave:
            return grave(chooser, reasons: [])
        case .commitment:
            // Senza un impegno nel racconto, uno di prova.
            let commitment = today.reading.importantCommitment
                ?? StoryReading.Commitment(name: "l'esame", words: "esame", forTomorrow: nil)
            return MorningDecision(response: .commitment, commitment: commitment)
        case .fullDay, .fullDayGoal:
            return fullDay(chooser, heavy: heavy, variant: branch == .fullDayGoal, reasons: [])
        case .pauseProposal:
            return pauseProposal(today, memory: memory, phrases: phrases, reasons: [])
        case .appWrites, .userWrites:
            let size = heavy ? .tiny : self.size(today, memory: memory, mood: mood.mood).size
            let rule = typeRule(reading: today.reading, memory: memory, mood: mood.mood, phrases: phrases)
            let slot = Slot(size: size, rule: rule, heavyOnly: heavy)
            var decision = MorningDecision(response: branch == .appWrites ? .appWrites : .userWrites, size: size)
            if branch == .appWrites {
                decision.goal = chooser.pick(slot)
            } else {
                decision.examples = chooser.examples(slot)
            }
            return decision
        }
    }
}
#endif

private extension GoalSize {
    var rank: Int {
        switch self {
        case .tiny: 0
        case .small: 1
        case .larger: 2
        }
    }

    var maxMinutes: Int {
        switch self {
        case .tiny: 5
        case .small: 15
        case .larger: 60
        }
    }
}

/// La risposta del motore alla mattina di oggi.
struct MorningDecision {
    enum Response: String, CaseIterable {
        case support, pauseDay, grave, commitment, fullDay, pauseProposal, appWrites, userWrites

        var title: String {
            switch self {
            case .support: "Supporto"
            case .pauseDay: "10d · Giorno libero"
            case .grave: "Fatto grave"
            case .commitment: "Oggi c'è già"
            case .fullDay: "10c · Oggi niente"
            case .pauseProposal: "Pausa proposta"
            case .appWrites: "3c · Scrivo io"
            case .userWrites: "3d · Chiedo a te"
            }
        }

        /// Come si salva, con l'obiettivo del giorno, la prima risposta dell'app (`DailyGoal.outcome`):
        /// la memoria la rilegge, per esempio per non riproporre la pausa.
        var savedOutcome: CheckInOutcome {
            switch self {
            case .appWrites: .appWritesGoal
            case .userWrites: .userWritesGoal
            case .fullDay: .fullDay
            case .pauseDay: .pauseDay
            case .pauseProposal: .pauseProposed
            case .commitment: .commitment
            case .grave: .grave
            case .support: .support
            }
        }
    }

    var response: Response
    /// 3c dopo una giornata piena in un periodo tranquillo: la schermata dice che la giornata è piena.
    var isFullDayVariant = false
    var commitment: StoryReading.Commitment?
    /// L'obiettivo della 3c, la «cosa piccola» del fatto grave, «Dammi comunque» della 10c.
    var goal: MorningEngine.Proposal?
    /// I due esempi della 3d.
    var examples: [MorningEngine.Proposal] = []
    var size: GoalSize?
    var balance: MorningEngine.Balance?
    /// Il perché della risposta e della grandezza; quello della frase sta nella proposta.
    var reasons: [String] = []
    /// Se la pausa proposta non la prende: la scala riprende, e risponde questo.
    var declined: [MorningDecision] = []

    init(response: Response, commitment: StoryReading.Commitment? = nil, size: GoalSize? = nil, reasons: [String] = []) {
        self.response = response
        self.commitment = commitment
        self.size = size
        self.reasons = reasons
    }

    var ifDeclined: MorningDecision? { declined.first }

    /// Il perché intero, come si salva con l'obiettivo: la risposta, poi la frase scelta.
    var allReasons: [String] {
        reasons + (goal?.why ?? []) + examples.enumerated().flatMap { index, example in
            example.why.map { "Esempio \(index + 1). " + $0 }
        }
    }

    /// In una riga: la risposta, e la grandezza quando c'è un obiettivo.
    var headline: String {
        var text = response.title
        if isFullDayVariant { text += ", giornata piena" }
        if let size, goal != nil || !examples.isEmpty { text += " · " + size.title }
        return text
    }
}
