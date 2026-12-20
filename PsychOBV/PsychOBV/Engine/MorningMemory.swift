import Foundation

/// La memoria del motore del mattino (Fase 9, passo 5).
///
/// Rilegge le ultime due settimane della persona e le riassume in pochi segnali, ognuno col suo
/// perché. **Non decide niente**: la decisione è del passo 6, che mette insieme questi segnali,
/// il racconto di oggi (il lettore) e il cursore. Le regole sono quelle di algoritmo.md (sezioni
/// 4, 5, 6 e la taratura); i numeri che mancavano li ha scelti Daniele a pop-up (sezione 12).
///
/// Qui ci sono solo conti su valori semplici, così si provano senza database: i giorni li prepara
/// `MorningMemory+Store.swift` dai dati dell'app. Tutto resta sul telefono.
enum MorningMemory {
    // MARK: - I numeri (algoritmo.md, sezione 12)

    /// Le ultime due settimane.
    static let windowDays = 14
    /// I giorni vicini pesano di più: metà dopo una settimana.
    static let halfLifeDays = 7.0
    /// I primi giorni: finché le risposte sono meno di sette.
    static let firstDaysAnswers = 7
    /// Un'assenza lunga: una settimana o più senza risposte. Dopo, si riparte piano per sette risposte.
    static let longAbsenceDays = 7
    static let returnAnswers = 7
    /// Periodo tranquillo: al massimo un giorno faticoso negli ultimi sette, con almeno tre risposte.
    static let calmWindowDays = 7
    static let calmMaxTiringDays = 1
    static let calmMinAnswers = 3
    /// Umore su e giù: almeno tre salti fra un giorno pesante e uno leggero.
    static let swingsForUpAndDown = 3
    /// «Di solito»: servono almeno cinque obiettivi.
    static let habitMinGoals = 5
    static let keepShare = 0.7
    static let keptDoneShare = 0.6
    static let ownShare = 0.5
    /// La stessa frase non torna prima di una settimana, per nessuno: la costanza non è ripetere gli
    /// stessi obiettivi. Vale anche per le frasi mostrate e non tenute: l'app non si ripete
    /// (decisioni di Daniele, 29 settembre 2026).
    static let noRepeatDays = 7
    /// Un gesto fatto almeno due volte. La memoria lo riconosce; il motore per ora non lo ripropone.
    static let habitRepeats = 2
    /// La pausa si propone al massimo una volta a settimana.
    static let pauseCooldownDays = 7
    /// E una volta sola per periodo pesante (versione 1.1, issue #41): il periodo è finito dopo
    /// tre giorni di fila non faticosi. Contano i giorni col mattino; quelli senza (il giorno
    /// libero, un giorno saltato) non contano e non interrompono; un giorno faticoso riparte da zero.
    static let calmDaysToEndHeavyPeriod = 3
    /// Come si salva la pausa proposta, presa o no (`CheckInOutcome.pauseProposed`).
    static let pauseProposedOutcome = CheckInOutcome.pauseProposed.rawValue

    // MARK: - I dati

    /// Un giorno dell'app (comincia alle 4), già messo insieme.
    struct Day {
        struct Goal {
            var mode: GoalGenerationMode
            var source: GoalSource?
            /// La prima risposta dell'app (`CheckInOutcome.rawValue`), se salvata (dal passo 1 in poi).
            var outcome: String?
            var completed: Bool
            var rerolls: Int = 0
            var askedAnyway: Bool = false
            var templateID: UUID?
            var category: String?
            var size: GoalSize?
            /// Le frasi mostrate quel giorno, anche quelle non tenute.
            var shown: [UUID] = []
        }

        var date: Date
        /// C'è il racconto del mattino (anche col cursore saltato).
        var hasMorningStory = false
        var morningValence: Double?
        var morningColor: MoodColor?
        var eveningColor: MoodColor?
        /// Il racconto del mattino: serve a vedere se parla di fatica.
        var story: String?
        /// Le parole della sera: servono a vedere se parlano di tensione, che dal 5 ottobre 2026
        /// fa contare la sera come pesante (algoritmo.md, sezione 17).
        var eveningWords: String?
        var goal: Goal?
        /// Il giorno libero della persona.
        var isPauseDay = false
        /// Saltato e tenuto con lo scudo.
        var shielded = false
        /// Quel giorno si è aperta la pagina di supporto: dal mattino, dalla sera, da un pensiero o
        /// dalla riga del giorno saltato. Conta come giorno faticoso, e il giorno dopo l'app va più
        /// piano (algoritmo.md, versione 1.0, decisione 2).
        var supportShown = false

        /// Ha risposto: il racconto del mattino o un obiettivo (anche giornata piena o giorno libero).
        var answered: Bool { hasMorningStory || morningColor != nil || morningValence != nil || story != nil || goal != nil }
    }

    struct Profile {
        var creationDate: Date
        var motivation: OnboardingMotivation?
        var freeTime: OnboardingFreeTime?
        var pauseWeekday: Int?
    }

    // MARK: - Leggere

    /// - Parameters:
    ///   - days: i giorni passati, fino a ieri, in qualunque ordine. Quelli senza risposta si
    ///     possono omettere: la memoria li ricava dalle date.
    ///   - today: il giorno dell'app di oggi.
    static func read(days: [Day], profile: Profile, today: Date, calendar: Calendar = .current,
                     lexicon: StoryLexicon? = nil) -> MemoryReading {
        let today = calendar.startOfDay(for: today)
        func age(_ date: Date) -> Int { calendar.dateComponents([.day], from: calendar.startOfDay(for: date), to: today).day ?? 0 }
        let past = days.filter { age($0.date) >= 1 }.sorted { $0.date < $1.date }
        let answered = past.filter(\.answered)
        let window = past.filter { age($0.date) <= windowDays }
        func weight(_ day: Day) -> Double { pow(0.5, Double(age(day.date) - 1) / halfLifeDays) }

        var reading = MemoryReading(profile: profile)
        reading.answeredDays = answered.count
        reading.hasAnyRealGoal = past.contains { $0.goal.map { [.direct, .userWritten].contains($0.mode) } ?? false }

        // Da quanto la usa, e le assenze.
        if let last = answered.last {
            reading.daysSinceLastAnswer = age(last.date)
            let gapBeforeToday = age(last.date) - 1
            if gapBeforeToday >= longAbsenceDays {
                reading.returnAnswers = 0
                reading.absenceDays = gapBeforeToday
            } else {
                for index in answered.indices.dropFirst().reversed() {
                    let gap = age(answered[index - 1].date) - age(answered[index].date) - 1
                    if gap >= longAbsenceDays {
                        reading.returnAnswers = answered.count - index
                        reading.absenceDays = gap
                        break
                    }
                }
            }
        }

        let lexicon = lexicon ?? .shared

        // Ieri.
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: today) {
            let day = past.first { calendar.isDate($0.date, inSameDayAs: yesterday) }
            let isPauseDay = day?.isPauseDay ?? (profile.pauseWeekday == calendar.component(.weekday, from: yesterday))
            // Prima del primo giorno usato non si salta niente.
            let started = answered.first.map { $0.date <= yesterday } ?? false
            reading.yesterdaySkipped = started && !(day?.answered ?? false) && !isPauseDay
            reading.yesterdayShielded = reading.yesterdaySkipped && (day?.shielded ?? false)
            reading.yesterdaySupport = day?.supportShown ?? false
            // Ieri senza obiettivo: il giorno libero, la pausa presa, «Per oggi niente», il supporto
            // (si salvano tutti come pausa). Oggi la pausa non si propone (versione 1.1).
            reading.yesterdayWithoutGoal = day?.goal?.mode == .pause || (isPauseDay && day?.goal == nil)
            if let evening = day?.eveningColor, evening == .pesante || evening == .pieno {
                reading.yesterdayEvening = evening
            } else if let day {
                reading.yesterdayEveningTension = eveningTension(day, lexicon: lexicon)
            }
            if let goal = day?.goal, [.direct, .userWritten].contains(goal.mode) {
                reading.yesterdayGoalDone = goal.completed
            }
        }

        // L'umore: un valore per giorno, dal cursore del mattino e dal colore della sera.
        var values: [(day: Day, value: Double)] = []
        for day in window where day.answered {
            let morning = day.morningValence ?? day.morningColor.flatMap { MoodScale.typicalValue(for: $0) }
            let evening = day.eveningColor.flatMap { MoodScale.typicalValue(for: $0) }
            let parts = [morning, evening].compactMap { $0 }
            if !parts.isEmpty { values.append((day, parts.reduce(0, +) / Double(parts.count))) }

            let tiring = isTiring(day, lexicon: lexicon)
            reading.days.append(MemoryReading.DayLine(date: day.date, answered: true, value: parts.isEmpty ? nil : parts.reduce(0, +) / Double(parts.count),
                                                      tiring: tiring.isTiring, tiringWhy: tiring.why, goal: day.goal,
                                                      morningColor: day.morningColor, eveningColor: day.eveningColor))
        }
        for day in window where !day.answered {
            reading.days.append(MemoryReading.DayLine(date: day.date, answered: false, value: nil, tiring: false, tiringWhy: nil,
                                                      goal: nil, morningColor: nil, eveningColor: nil))
        }
        reading.days.sort { $0.date > $1.date }

        if !values.isEmpty {
            let total = values.reduce(0) { $0 + weight($1.day) }
            reading.moodAverage = values.reduce(0) { $0 + weight($1.day) * $1.value } / total
            for (previous, next) in zip(values, values.dropFirst()) {
                let a = MoodScale.moodColor(for: previous.value), b = MoodScale.moodColor(for: next.value)
                if (a == .pesante && b == .leggero) || (a == .leggero && b == .pesante) { reading.swings += 1 }
            }
        }

        // I giorni faticosi: di fila fino a ieri, e nell'ultima settimana.
        var streak = 0
        var cursor = calendar.date(byAdding: .day, value: -1, to: today)
        while let date = cursor, let day = past.first(where: { calendar.isDate($0.date, inSameDayAs: date) }),
              day.answered, isTiring(day, lexicon: lexicon).isTiring {
            streak += 1
            cursor = calendar.date(byAdding: .day, value: -1, to: date)
        }
        reading.tiringStreak = streak
        let lastWeek = past.filter { age($0.date) <= calmWindowDays && $0.answered }
        reading.tiringDaysLastWeek = lastWeek.filter { isTiring($0, lexicon: lexicon).isTiring }.count
        reading.answersLastWeek = lastWeek.count

        // La pausa proposta di recente.
        reading.lastPauseProposal = past.last { $0.goal?.outcome == pauseProposedOutcome && age($0.date) <= pauseCooldownDays }?.date

        // E in questo periodo pesante (versione 1.1): dall'ultima pausa proposta, presa o no, ci
        // sono stati tre giorni di fila non faticosi? Se no, il periodo è ancora quello. Oltre le
        // due settimane i testi non si rileggono: lì «faticoso» lo dicono solo cursore e sera.
        if let proposal = past.last(where: { $0.goal?.outcome == pauseProposedOutcome }) {
            var calm = 0
            for day in past where day.date > proposal.date && calm < calmDaysToEndHeavyPeriod {
                if isTiring(day, lexicon: lexicon).isTiring {
                    calm = 0
                } else if day.hasMorningStory || day.morningColor != nil || day.morningValence != nil || day.story != nil {
                    calm += 1
                }
            }
            if calm < calmDaysToEndHeavyPeriod { reading.heavyPeriodPauseDaysAgo = age(proposal.date) }
        }

        // Domani è il giorno libero: oggi la pausa non si propone (versione 1.1).
        if let tomorrow = calendar.date(byAdding: .day, value: 1, to: today), let pauseWeekday = profile.pauseWeekday {
            reading.tomorrowIsPauseDay = calendar.component(.weekday, from: tomorrow) == pauseWeekday
        }

        // Come sceglie, e cosa fa. I giorni vecchi senza la prima risposta salvata la ricavano dal modo.
        var offered = 0.0, kept = 0.0, keptDone = 0.0, changed = 0.0, asked = 0.0, typed = 0.0
        var own = 0.0, ownDone = 0.0, app = 0.0, appDone = 0.0
        for day in window {
            guard let goal = day.goal else { continue }
            let w = weight(day)
            let outcome = goal.outcome ?? (goal.mode == .direct ? CheckInOutcome.appWritesGoal.rawValue
                                           : goal.mode == .userWritten ? CheckInOutcome.userWritesGoal.rawValue : nil)
            if outcome == CheckInOutcome.appWritesGoal.rawValue {
                reading.goalsConsidered += 1
                offered += w
                if goal.rerolls == 0, goal.source == .appPhrase {
                    kept += w
                    if goal.completed { keptDone += w }
                } else if goal.rerolls > 0 {
                    changed += w
                }
            } else if outcome == CheckInOutcome.userWritesGoal.rawValue {
                reading.goalsConsidered += 1
                asked += w
                if goal.source == .typed { typed += w }
            }
            switch goal.source {
            case .typed:
                own += w
                if goal.completed { ownDone += w }
            case .appPhrase, .example:
                app += w
                if goal.completed { appDone += w }
            default:
                break
            }
        }
        if reading.goalsConsidered >= habitMinGoals {
            if offered > 0, kept / offered >= keepShare, kept > 0, keptDone / kept >= keptDoneShare {
                reading.keepsProposals = true
            }
            if offered + asked > 0, (changed + typed) / (offered + asked) >= ownShare,
               own > 0, app > 0, ownDone / own > appDone / app {
                reading.choosesOwn = true
            }
        }
        reading.keptShare = offered > 0 ? kept / offered : nil
        reading.keptDoneShare = kept > 0 ? keptDone / kept : nil
        reading.ownShare = offered + asked > 0 ? (changed + typed) / (offered + asked) : nil
        reading.ownDoneShare = own > 0 ? ownDone / own : nil
        reading.appDoneShare = app > 0 ? appDone / app : nil

        // Quante volte è uscita ogni frase, da sempre: quando torna, torna con la variante dopo.
        for day in past {
            guard let goal = day.goal else { continue }
            for id in Set([goal.templateID].compactMap { $0 } + goal.shown) { reading.timesShown[id, default: 0] += 1 }
        }

        // Gli obiettivi recenti: date o solo mostrate, e quando.
        var repeats: [UUID: Int] = [:]
        for day in window {
            guard let goal = day.goal else { continue }
            let seen = Set([goal.templateID].compactMap { $0 } + goal.shown)
            for id in seen { reading.lastShown[id] = min(reading.lastShown[id] ?? Int.max, age(day.date)) }
            if age(day.date) <= noRepeatDays { reading.recentTemplateIDs.formUnion(seen) }
            if let id = goal.templateID, goal.completed { repeats[id, default: 0] += 1 }
            if let category = goal.category {
                reading.categories[category, default: MemoryReading.CategoryStat()].given += 1
                if goal.completed { reading.categories[category, default: MemoryReading.CategoryStat()].done += 1 }
            }
        }
        reading.habitTemplateIDs = Set(repeats.filter { $0.value >= habitRepeats }.keys)
        return reading
    }

    /// Un giorno è faticoso se la mattina o la sera sono pesanti o tese, se il racconto parla di
    /// fatica (algoritmo.md, sezione 6), se le parole della sera parlano di tensione (sezione 17) o
    /// se si è aperta la pagina di supporto (versione 1.0, decisione 2).
    static func isTiring(_ day: Day, lexicon: StoryLexicon) -> (isTiring: Bool, why: String?) {
        if day.supportShown { return (true, "pagina di supporto") }
        if let why = isTiring(valence: day.morningValence, color: day.morningColor, evening: day.eveningColor, fatigue: []) {
            return (true, why)
        }
        // I testi si rileggono solo se serve.
        if let story = day.story, !story.isEmpty,
           let why = isTiring(valence: nil, color: nil, evening: nil, fatigue: StoryReader.read(story, lexicon: lexicon).fatigue) {
            return (true, why)
        }
        if let words = eveningTension(day, lexicon: lexicon) {
            return (true, "sera tesa (\(words))")
        }
        return (false, nil)
    }

    /// Le parole di tensione della sera, «agitata», se ci sono. Valgono come quelle del mattino: non
    /// contano negate («non ero agitata») né riferite al giorno prima («ieri ero agitata»). Contano
    /// anche col cursore della sera su «bene»: è la scelta del 5 ottobre 2026 (sezione 17).
    static func eveningTension(_ day: Day, lexicon: StoryLexicon) -> String? {
        guard let words = day.eveningWords, !words.isEmpty else { return nil }
        let hits = StoryReader.read(words, lexicon: lexicon).tension
        guard !hits.isEmpty else { return nil }
        return hits.prefix(2).map { "«\($0.words)»" }.joined(separator: ", ")
    }

    /// Lo stesso conto dai pezzi: la mattina (cursore o colore), la sera, le parole di fatica già
    /// lette. Lo usa anche il motore per oggi, così «faticoso» vuol dire la stessa cosa.
    static func isTiring(valence: Double?, color: MoodColor?, evening: MoodColor?, fatigue: [StoryHit]) -> String? {
        if let valence, valence < 0.4 { return "mattina pesante" }
        if valence == nil, color == .pesante { return "mattina pesante" }
        if color == .pieno { return "mattina piena, troppo" }
        if evening == .pesante { return "sera pesante" }
        if evening == .pieno { return "sera piena, troppo" }
        if let first = fatigue.first { return "il racconto parla di fatica («\(first.words)»)" }
        return nil
    }
}

/// Quello che la memoria ricorda.
struct MemoryReading {
    struct CategoryStat {
        var given = 0
        var done = 0
    }

    struct DayLine: Identifiable {
        var id: Date { date }
        let date: Date
        let answered: Bool
        let value: Double?
        let tiring: Bool
        let tiringWhy: String?
        let goal: MorningMemory.Day.Goal?
        let morningColor: MoodColor?
        let eveningColor: MoodColor?
    }

    let profile: MorningMemory.Profile

    var answeredDays = 0
    var hasAnyRealGoal = false
    var daysSinceLastAnswer: Int?
    /// Dopo un'assenza lunga: quante risposte da allora (0 = oggi è il ritorno).
    var returnAnswers: Int?
    var absenceDays: Int?

    var yesterdaySkipped = false
    var yesterdayShielded = false
    /// Ieri si è aperta la pagina di supporto: oggi vale come il giorno dopo un salto.
    var yesterdaySupport = false
    /// La sera di ieri, se pesante o piena.
    var yesterdayEvening: MoodColor?
    /// Le parole di tensione della sera di ieri, quando il colore non era già pesante o pieno: la
    /// sera conta come pesante (sezione 17).
    var yesterdayEveningTension: String?
    /// L'obiettivo di ieri, se c'era: fatto o no.
    var yesterdayGoalDone: Bool?

    var moodAverage: Double?
    var swings = 0
    var tiringStreak = 0
    var tiringDaysLastWeek = 0
    var answersLastWeek = 0
    var lastPauseProposal: Date?
    /// La pausa è già stata proposta in questo periodo pesante, tanti giorni fa: da allora non ci
    /// sono stati tre giorni di fila non faticosi. `nil` = mai proposta, o il periodo è finito.
    var heavyPeriodPauseDaysAgo: Int?
    /// Ieri non c'era un obiettivo: giorno libero, pausa presa, «Per oggi niente», supporto.
    var yesterdayWithoutGoal = false
    /// Domani è il giorno libero della persona.
    var tomorrowIsPauseDay = false

    var goalsConsidered = 0
    var keepsProposals = false
    var choosesOwn = false
    var keptShare: Double?
    var keptDoneShare: Double?
    var ownShare: Double?
    var ownDoneShare: Double?
    var appDoneShare: Double?

    var recentTemplateIDs: Set<UUID> = []
    /// Nelle due settimane: quanti giorni fa è stata vista l'ultima volta ogni frase.
    var lastShown: [UUID: Int] = [:]
    /// Da sempre: in quanti giorni è uscita ogni frase, data o solo mostrata.
    var timesShown: [UUID: Int] = [:]
    var habitTemplateIDs: Set<UUID> = []
    var categories: [String: CategoryStat] = [:]
    /// Le ultime due settimane, dal giorno più vicino.
    var days: [DayLine] = []

    init(profile: MorningMemory.Profile) {
        self.profile = profile
    }

    // MARK: - I segnali, come li usa la taratura

    var isFirstDays: Bool { answeredDays < MorningMemory.firstDaysAnswers }
    var isReturning: Bool { (returnAnswers ?? MorningMemory.returnAnswers) < MorningMemory.returnAnswers }
    var isUpAndDown: Bool { swings >= MorningMemory.swingsForUpAndDown }
    var isCalmPeriod: Bool {
        answersLastWeek >= MorningMemory.calmMinAnswers && tiringDaysLastWeek <= MorningMemory.calmMaxTiringDays
    }
    var pauseProposedRecently: Bool { lastPauseProposal != nil }
    /// La pausa è già stata proposta in questo periodo pesante (versione 1.1).
    var pauseProposedThisHeavyPeriod: Bool { heavyPeriodPauseDaysAgo != nil }

    /// I segni della bilancia che vengono dallo storico (taratura, seconda versione).
    var balanceSigns: [(label: String, weight: Int)] {
        var signs: [(String, Int)] = []
        if keepsProposals { signs.append(("tiene le proposte", 1)) }
        if choosesOwn { signs.append(("sceglie da sé", -2)) }
        if isUpAndDown { signs.append(("umore su e giù", -1)) }
        // Il giorno del ritorno anche ieri era saltato: conta il ritorno, non due volte.
        if yesterdaySkipped, returnAnswers != 0 { signs.append(("giorno dopo un salto", -1)) }
        // Il giorno dopo il supporto vale come il giorno dopo un salto, e non si somma con lui.
        if yesterdaySupport, !yesterdaySkipped { signs.append(("giorno dopo il supporto", -1)) }
        if isFirstDays { signs.append(("primi giorni", -1)) } else if isReturning { signs.append(("ritorno dopo un'assenza", -1)) }
        return signs
    }

    /// Perché l'obiettivo di oggi scende di una misura. Anche con più motivi, si scende di una sola.
    var sizeReductions: [String] {
        var reasons: [String] = []
        if let evening = yesterdayEvening { reasons.append(evening == .pieno ? "ieri sera piena, troppo" : "ieri sera pesante") }
        if let words = yesterdayEveningTension { reasons.append("ieri sera tesa (\(words))") }
        if yesterdayGoalDone == false { reasons.append("obiettivo di ieri non fatto") }
        if yesterdaySkipped { reasons.append("giorno dopo un salto") }
        if yesterdaySupport { reasons.append("giorno dopo il supporto") }
        return reasons
    }

    /// Il tetto a «piccolo»: primi giorni e ritorno dopo un'assenza. (L'ora la guarda il passo 6.)
    var sizeCap: GoalSize? { isFirstDays || isReturning ? .small : nil }

    // MARK: - In parole

    var summary: [String] {
        func percent(_ value: Double?) -> String { value.map { "\(Int(($0 * 100).rounded()))%" } ?? "—" }
        var lines: [String] = []
        if isFirstDays {
            lines.append("Primi giorni: \(answeredDays) \(answeredDays == 1 ? "risposta" : "risposte") finora, ne servono \(MorningMemory.firstDaysAnswers)")
        } else {
            lines.append("Risposte finora: \(answeredDays)")
        }
        if let absence = absenceDays, isReturning {
            lines.append("Ritorno dopo \(absence) giorni senza risposte: \(returnAnswers ?? 0) risposte da allora, si riparte piano per \(MorningMemory.returnAnswers)")
        }
        if !hasAnyRealGoal { lines.append("Nessun obiettivo ancora: il primo lo scrive la persona") }

        var yesterday: [String] = []
        if yesterdaySkipped { yesterday.append(yesterdayShielded ? "saltato, tenuto con lo scudo" : "saltato") }
        if yesterdaySupport { yesterday.append("pagina di supporto") }
        if let evening = yesterdayEvening { yesterday.append(evening == .pieno ? "sera piena, troppo" : "sera pesante") }
        if let words = yesterdayEveningTension { yesterday.append("sera tesa (\(words))") }
        if let done = yesterdayGoalDone { yesterday.append(done ? "obiettivo fatto" : "obiettivo non fatto") }
        if !yesterday.isEmpty { lines.append("Ieri: " + yesterday.joined(separator: ", ")) }

        if let average = moodAverage {
            let band = MoodScale.moodColor(for: average)
            let word = band == .leggero ? "per lo più leggero" : band == .pesante ? "per lo più pesante" : "né su né giù"
            lines.append("Umore delle ultime due settimane: \(word); \(swings) \(swings == 1 ? "salto" : "salti")\(isUpAndDown ? ", va su e giù" : "")")
        }
        lines.append("Giorni faticosi di fila fino a ieri: \(tiringStreak)")
        lines.append("Ultimi 7 giorni: \(tiringDaysLastWeek) faticosi su \(answersLastWeek) con risposta — \(isCalmPeriod ? "periodo tranquillo" : "non è un periodo tranquillo")")
        if pauseProposedRecently { lines.append("Pausa già proposta negli ultimi 7 giorni: non si ripropone") }
        if let ago = heavyPeriodPauseDaysAgo {
            lines.append("Pausa già proposta in questo periodo pesante (\(ago) giorni fa): torna solo dopo \(MorningMemory.calmDaysToEndHeavyPeriod) giorni di fila non faticosi")
        }
        if yesterdayWithoutGoal { lines.append("Ieri senza obiettivo: oggi la pausa non si propone") }
        if tomorrowIsPauseDay { lines.append("Domani è il giorno libero: oggi la pausa non si propone") }

        if goalsConsidered < MorningMemory.habitMinGoals {
            lines.append("Come sceglie: \(goalsConsidered) obiettivi nelle due settimane, ne servono \(MorningMemory.habitMinGoals) per dirlo")
        } else {
            var parts: [String] = []
            if let keptShare { parts.append("tiene \(percent(keptShare)) delle proposte" + (keptDoneShare.map { " e ne fa \(percent($0))" } ?? "")) }
            if let ownShare { parts.append("sceglie da sé \(percent(ownShare)) delle volte") }
            if let ownDoneShare, let appDoneShare {
                parts.append("fa \(percent(ownDoneShare)) dei suoi obiettivi e \(percent(appDoneShare)) di quelli dell'app")
            }
            lines.append("Come sceglie: " + parts.joined(separator: "; "))
            if keepsProposals { lines.append("Di solito tiene le proposte e le fa") }
            if choosesOwn { lines.append("Di solito sceglie da sé, e i suoi obiettivi li fa di più") }
        }
        if !recentTemplateIDs.isEmpty { lines.append("Frasi date o mostrate negli ultimi 7 giorni: \(recentTemplateIDs.count), non tornano") }
        if !habitTemplateIDs.isEmpty { lines.append("Gesti fatti più volte: \(habitTemplateIDs.count)") }
        let signs = balanceSigns
        lines.append("Sulla bilancia dallo storico: " + (signs.isEmpty ? "niente" : signs.map { "\($0.label) \($0.weight > 0 ? "+" : "−")\(abs($0.weight))" }.joined(separator: " · ")))
        let reductions = sizeReductions
        if !reductions.isEmpty { lines.append("Grandezza: una misura in meno (\(reductions.joined(separator: ", ")))") }
        if sizeCap != nil { lines.append("Grandezza: al massimo piccolo (\(isFirstDays ? "primi giorni" : "ritorno"))") }
        if let motivation = profile.motivation { lines.append("Onboarding: «\(motivation.title)»" + (profile.freeTime.map { ", tempo libero «\($0.title)»" } ?? "")) }
        return lines
    }
}
