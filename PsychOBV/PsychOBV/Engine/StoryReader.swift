import Foundation
import NaturalLanguage

/// Il lettore del racconto del mattino (Fase 9, passo 4).
///
/// Legge il racconto con il dizionario (`StoryLexicon`) e ne ricava dei segnali: impegni,
/// fatica, tensione, fatti gravi, di cosa parla, quanto è chiaro. **Non decide niente**: la
/// risposta la sceglie il motore, mettendo insieme questi segnali, il cursore e lo storico.
/// E se il cursore dice una cosa e le parole un'altra, vince il cursore (algoritmo.md, sezione 2).
///
/// Deterministico: stesso testo, stessa lettura. Tutto sul telefono. L'unico aiuto oltre al
/// dizionario è la forma base delle parole di Apple, quando il telefono ce l'ha: aggiunge
/// parole riconosciute, non cambia quelle che il dizionario riconosce da sé, e la lettura dice
/// quando è stata usata (algoritmo.md, sezione 9). Nella versione 1.0 resta acceso (Daniele, 4
/// novembre 2026, al posto della decisione 3 che lo spegneva).
///
/// Come legge:
/// 1. spezza il testo in parole, pezzi fra la punteggiatura e pezzi di frase («e», «ma», «poi»);
/// 2. cerca le voci del dizionario; dove due voci della stessa categoria si sovrappongono
///    vince la più lunga, e un modo di dire spegne le parole che ha dentro;
/// 3. mette ogni cosa nel suo giorno: «ieri», «domani», e «ho avuto» per quello che è già
///    successo (conta solo per gli impegni: «ho dormito male» vale per oggi);
/// 4. applica le negazioni: «niente riunioni» non è un impegno;
/// 5. tira le somme.
enum StoryReader {
    /// Il dizionario e il modello della lingua si caricano la prima volta che servono, e ci
    /// mettono quasi mezzo secondo: chi sa che serviranno li fa caricare adesso, in sottofondo,
    /// mentre la persona scrive (il check-in del mattino, la sera, i pensieri del momento). Dopo
    /// «Avanti» o «Salva» l'attesa è quella voluta, non uno schermo fermo.
    static func warmUp() {
        Task.detached(priority: .utility) {
            _ = StoryLexicon.shared
            _ = StoryLemmas.lemmas(in: "Stamattina ho dormito poco.")
        }
    }

    #if DEBUG
    /// Solo per il banco delle mille persone (`Debug/PopulationBench.swift`): i racconti già letti,
    /// perché la memoria rilegge ogni mattina quelli delle ultime due settimane e, per novantamila
    /// mattine, l'aiuto di Apple sulle parole costerebbe ore. Stesso testo, stessa lettura: la
    /// risposta non cambia. Spento (`nil`) fuori dal banco, e nella Release non esiste.
    static var benchCache: [String: StoryReading]?
    #endif

    static func read(_ text: String, lexicon: StoryLexicon? = nil, useLemmas: Bool = true) -> StoryReading {
        #if DEBUG
        if benchCache != nil {
            let key = (useLemmas ? "L|" : "N|") + text
            if let cached = benchCache?[key] { return cached }
            let reading = readText(text, lexicon: lexicon, useLemmas: useLemmas)
            benchCache?[key] = reading
            return reading
        }
        #endif
        return readText(text, lexicon: lexicon, useLemmas: useLemmas)
    }

    private static func readText(_ text: String, lexicon: StoryLexicon?, useLemmas: Bool) -> StoryReading {
        let lexicon = lexicon ?? .shared
        var tokens = StoryTokenizer.tokens(of: text, abbreviations: lexicon.abbreviations)
        assignClauses(&tokens)

        var usedLemmaHelp = false
        if useLemmas, StoryLemmas.isAvailable {
            let lemmas = StoryLemmas.lemmas(in: text)
            for index in tokens.indices {
                guard let lemma = lemmas[tokens[index].range.lowerBound] else { continue }
                let norm = ItalianStemmer.normalize(lemma)
                if norm != tokens[index].norm { tokens[index].lemma = norm }
            }
        }

        var raw = matches(of: lexicon, in: tokens)
        raw = resolveOverlaps(raw)
        raw = applyIdioms(raw)
        if tokens.contains(where: { $0.lemma != nil }) {
            let helped = lemmaMatches(of: lexicon, in: tokens, besides: raw)
            if !helped.isEmpty {
                raw = applyIdioms(resolveOverlaps(raw + helped))
                usedLemmaHelp = raw.contains(where: \.viaLemma)
            }
        }

        let clauseTimes = times(of: tokens, hits: raw, lexicon: lexicon)
        let pastClauses = pastTenseClauses(in: tokens)
        let negated = negatedHits(raw, tokens: tokens, lexicon: lexicon)

        let hits: [StoryHit] = raw.enumerated().map { index, hit in
            let clause = tokens[hit.start].clause
            return StoryHit(
                id: index,
                category: hit.entry.category,
                entry: hit.entry.text,
                isVerb: hit.entry.isVerb,
                words: String(text[tokens[hit.start].range.lowerBound..<tokens[hit.end - 1].range.upperBound]),
                tokens: hit.start..<hit.end,
                clause: clause,
                time: ownTime(of: hit, among: raw, tokens: tokens, lexicon: lexicon) ?? clauseTimes[clause] ?? .today,
                pastTense: pastClauses.contains(clause),
                negated: negated.contains(index),
                viaLemma: hit.viaLemma)
        }
        .sorted { ($0.tokens.lowerBound, $0.category) < ($1.tokens.lowerBound, $1.category) }

        return StoryReading(text: text, tokens: tokens, hits: hits, lexicon: lexicon, usedLemmas: usedLemmaHelp)
    }

    // MARK: - Pezzi di frase

    /// Le parole che aprono un pezzo di frase nuovo. «e» senza accento: «è» non spezza niente.
    private static let conjunctions: Set<String> = ["e", "ed", "ma", "però", "pero", "poi", "invece", "mentre", "quindi"]

    private static func assignClauses(_ tokens: inout [StoryToken]) {
        var clause = 0
        for index in tokens.indices {
            if index > 0, tokens[index].chunk != tokens[index - 1].chunk || conjunctions.contains(tokens[index].word) {
                clause += 1
            }
            tokens[index].clause = clause
        }
    }

    // MARK: - Cercare le voci

    private struct RawHit {
        let entry: StoryLexicon.Entry
        let order: Int
        let start: Int
        let end: Int
        let viaLemma: Bool

        var length: Int { end - start }
        func overlaps(_ other: RawHit) -> Bool { start < other.end && other.start < end }
    }

    /// Fra le parti di un'espressione possono stare fino a due parole di rinforzo:
    /// «dormito proprio male», «non ho più forze», «va un po' meglio».
    private static let fillers: Set<String> = [
        "molto", "proprio", "davvero", "veramente", "tanto", "troppo", "cosi", "parecchio", "super",
        "abbastanza", "pure", "anche", "ancora", "gia", "piu", "mai", "un", "po"]

    private static func matches(of lexicon: StoryLexicon, in tokens: [StoryToken]) -> [RawHit] {
        var hits: [RawHit] = []
        for (order, entry) in lexicon.entries.enumerated() {
            for start in tokens.indices {
                if let end = match(entry.parts, at: start, in: tokens) {
                    hits.append(RawHit(entry: entry, order: order, start: start, end: end, viaLemma: false))
                }
            }
        }
        return hits
    }

    private static func match(_ parts: [StoryLexicon.Part], at start: Int, in tokens: [StoryToken]) -> Int? {
        let chunk = tokens[start].chunk
        var index = start
        for (position, part) in parts.enumerated() {
            if position > 0 {
                var skipped = 0
                while skipped < 2, index < tokens.count, tokens[index].chunk == chunk,
                      !matches(part, tokens[index]), fillers.contains(tokens[index].norm) {
                    index += 1
                    skipped += 1
                }
            }
            guard index < tokens.count, tokens[index].chunk == chunk, matches(part, tokens[index]) else { return nil }
            index += 1
        }
        return index
    }

    private static func matches(_ part: StoryLexicon.Part, _ token: StoryToken) -> Bool {
        switch part {
        case .stem(let stem): token.stem == stem
        case .exact(let word): token.norm == word || isSuperlative(token.norm, of: word)
        }
    }

    /// «malissimo» per «male», «benissimo» per «bene».
    private static func isSuperlative(_ word: String, of base: String) -> Bool {
        guard base.count >= 3, word.count == base.count + 5 || word.count == base.count + 6 else { return false }
        let root = "aeio".contains(base.last ?? " ") ? String(base.dropLast()) : base
        guard word.hasPrefix(root + "issim"), word.count == root.count + 6 else { return false }
        return "oaie".contains(word.last ?? " ")
    }

    /// L'aiuto di Apple: una parola che il dizionario non ha riconosciuto da sé si riprova con
    /// la sua forma base («vidi» → «vedere»). Solo voci di una parola, e solo in più.
    private static func lemmaMatches(of lexicon: StoryLexicon, in tokens: [StoryToken], besides hits: [RawHit]) -> [RawHit] {
        let covered = Set(hits.flatMap { Array($0.start..<$0.end) })
        var found: [RawHit] = []
        for (order, entry) in lexicon.entries.enumerated() where entry.parts.count == 1 {
            for index in tokens.indices where !covered.contains(index) {
                guard let lemma = tokens[index].lemma else { continue }
                let recognized = switch entry.parts[0] {
                case .stem(let stem): ItalianStemmer.stem(lemma) == stem
                case .exact(let word): lemma == word
                }
                if recognized {
                    found.append(RawHit(entry: entry, order: order, start: index, end: index + 1, viaLemma: true))
                }
            }
        }
        return found
    }

    /// Dentro lo stesso posto (una categoria, o i suoi verbi) le voci non si sovrappongono:
    /// vince la più lunga, a parità la prima nel testo, poi la prima nel dizionario.
    private static func resolveOverlaps(_ hits: [RawHit]) -> [RawHit] {
        var kept: [RawHit] = []
        for (_, group) in Dictionary(grouping: hits, by: \.entry.slot) {
            let ordered = group.sorted { ($1.length, $0.start, $0.order) < ($0.length, $1.start, $1.order) }
            var taken: [RawHit] = []
            for hit in ordered where !taken.contains(where: { $0.overlaps(hit) }) {
                taken.append(hit)
            }
            kept += taken
        }
        return kept.sorted { ($0.start, $0.order) < ($1.start, $1.order) }
    }

    static let idiomCategory = "modi-di-dire"
    /// I modi di dire che non sono rischio: «mi ammazzo dalle risate» (Fase 10, algoritmo.md,
    /// sezione 16).
    static let notRiskCategory = "non-rischio"

    /// Un modo di dire spegne le voci di altre categorie che tocca: «ho passato l'esame» non è
    /// l'esame di oggi. Se il modo di dire sta anche in un'altra categoria (stesso tratto di
    /// testo), quella resta: «non vedo l'ora» è anche umore buono.
    ///
    /// Rischio e violenza no: li spegne solo un modo di dire della lista «Non è rischio», e solo
    /// se li contiene per intero. «Mi ammazzo di lavoro» non è rischio; in «mi ammazzo di lavoro e
    /// stasera mi ammazzo» il secondo sì.
    private static func applyIdioms(_ hits: [RawHit]) -> [RawHit] {
        let idioms = hits.filter { $0.entry.category == idiomCategory }
        let harmless = hits.filter { $0.entry.category == notRiskCategory }
        guard !idioms.isEmpty || !harmless.isEmpty else { return hits }
        return hits.filter { hit in
            if alwaysCounting.contains(hit.entry.category) {
                return !harmless.contains { $0.start <= hit.start && hit.end <= $0.end }
            }
            return hit.entry.category == idiomCategory || hit.entry.category == notRiskCategory || !idioms.contains { idiom in
                idiom.overlaps(hit) && !(idiom.start == hit.start && idiom.end == hit.end)
            }
        }
    }

    // MARK: - Quando

    static let timeCategory = "tempo"

    /// «Da ieri», «dalle sette»: una cosa cominciata prima che dura ancora. Il tempo non la sposta.
    private static let since: Set<String> = ["da", "dal", "dalla", "dalle", "dai", "fin", "sin"]

    /// Il giorno di ogni pezzo di frase: quello della sua prima parola di tempo, altrimenti
    /// quello del pezzo prima nella stessa frase. Ogni frase nuova riparte da oggi.
    private static func times(of tokens: [StoryToken], hits: [RawHit], lexicon: StoryLexicon) -> [Int: StoryTime] {
        var markers: [Int: StoryTime] = [:]
        for hit in hits where hit.entry.category == timeCategory {
            if hit.start > 0, since.contains(tokens[hit.start - 1].norm) { continue }
            let clause = tokens[hit.start].clause
            if markers[clause] == nil, let time = lexicon.timeMarkers[ItalianStemmer.normalize(hit.entry.text)] {
                markers[clause] = time
            }
        }
        var result: [Int: StoryTime] = [:]
        var current = StoryTime.today
        var sentence = -1
        for token in tokens where result[token.clause] == nil {
            if token.sentence != sentence {
                sentence = token.sentence
                current = .today
            }
            if let marker = markers[token.clause] { current = marker }
            result[token.clause] = current
        }
        return result
    }

    /// Una parola di tempo attaccata a una voce vale per lei, anche se il pezzo di frase dice
    /// altro: «oggi ripasso per l'esame di domani», l'esame è domani; «l'esame della settimana
    /// prossima», più avanti.
    private static func ownTime(of hit: RawHit, among hits: [RawHit], tokens: [StoryToken], lexicon: StoryLexicon) -> StoryTime? {
        guard hit.entry.category != timeCategory else { return nil }
        var index = hit.end
        for _ in 0..<2 {
            guard index < tokens.count, tokens[index].clause == tokens[hit.start].clause else { return nil }
            if let marker = hits.first(where: { $0.entry.category == timeCategory && $0.start == index }) {
                return lexicon.timeMarkers[ItalianStemmer.normalize(marker.entry.text)]
            }
            guard ["di", "del", "della", "dello", "per"].contains(tokens[index].norm) else { return nil }
            index += 1
        }
        return nil
    }

    private static let avere: Set<String> = ["ho", "hai", "ha", "abbiamo", "avete", "hanno"]
    private static let essere: Set<String> = ["sono", "sei", "è", "siamo", "siete"]
    private static let participleEndings = ["ato", "ata", "ati", "ate", "uto", "uta", "uti", "ute", "ito", "ita", "iti", "ite"]
    private static let irregularParticiples: Set<String> = [
        "fatto", "fatta", "fatti", "fatte", "visto", "vista", "visti", "viste", "preso", "presa", "presi", "prese",
        "messo", "messa", "detto", "detta", "scritto", "scritta", "letto", "letta", "chiuso", "chiusa", "perso",
        "persa", "vinto", "vinta", "rotto", "rotta", "speso", "deciso", "chiesto", "risposto", "aperto", "aperta",
        "sofferto", "pianto", "riso", "corso", "successo", "accaduto", "stato", "stata"]
    /// Con «essere», solo i verbi di movimento e di stato: «sono andata» è passato, «sono
    /// agitata» no.
    private static let essereParticiples = ["stat", "andat", "uscit", "tornat", "venut", "arrivat", "partit",
                                            "rimast", "passat", "entrat", "rientrat", "salit", "sces", "nat", "mort", "success"]
    private static let adverbsBeforeParticiple: Set<String> = [
        "gia", "appena", "mai", "sempre", "anche", "ancora", "molto", "poco", "tanto", "proprio", "davvero",
        "bene", "male", "finalmente", "pure", "solo", "piu"]

    /// I pezzi di frase al passato prossimo: «ho avuto», «ho passato», «sono stata».
    private static func pastTenseClauses(in tokens: [StoryToken]) -> Set<Int> {
        var result: Set<Int> = []
        for (index, token) in tokens.enumerated() {
            let withAvere = avere.contains(token.word)
            guard withAvere || essere.contains(token.word) else { continue }
            var next = index + 1
            while next < tokens.count, tokens[next].clause == token.clause, adverbsBeforeParticiple.contains(tokens[next].norm) {
                next += 1
            }
            guard next < tokens.count, tokens[next].clause == token.clause else { continue }
            let candidate = tokens[next].norm
            let isParticiple = withAvere
                ? participleEndings.contains(where: candidate.hasSuffix) || irregularParticiples.contains(candidate)
                : essereParticiples.contains(where: candidate.hasPrefix)
            if isParticiple, candidate.count > 3 { result.insert(token.clause) }
        }
        return result
    }

    // MARK: - Negazioni

    /// Le parole che una negazione salta per arrivare a quella che nega: «non sono stanca»,
    /// «non ho una riunione».
    private static let skippable: Set<String> = [
        "il", "lo", "la", "i", "gli", "le", "l", "un", "uno", "una", "di", "a", "da", "in", "con", "su", "per",
        "ho", "hai", "ha", "abbiamo", "avete", "hanno", "sono", "sei", "e", "siamo", "siete", "sto", "stai", "sta",
        "stiamo", "state", "stanno", "mi", "ti", "si", "ci", "vi", "ne", "c", "molto", "troppo", "tanto", "poco",
        "proprio", "davvero", "mica", "piu", "ancora", "gia", "mai", "affatto", "po"]
    /// «Non ho niente da fare»: in italiano due negazioni non si annullano.
    private static let concord: Set<String> = ["niente", "nulla", "nessun", "nessuna", "nessuno", "mai",
                                               "neanche", "nemmeno", "neppure", "né"]

    static let riskCategory = "rischio"
    static let violenceCategory = "violenza"
    /// Rischio e violenza contano sempre: nessuna negazione li spegne, e nessun modo di dire
    /// tranne quelli della lista «Non è rischio». Nel dubbio il messaggio di supporto si mostra
    /// (algoritmo.md, sezioni 7, 11 e 16).
    static let alwaysCounting: Set<String> = [riskCategory, violenceCategory]

    /// Quali voci sono negate. Una negazione che apre un'espressione («non ho tempo», «senza
    /// energia») appartiene all'espressione, e nega solo le voci di altre categorie che stanno
    /// dentro («ho tempo»), non i temi: «non ho dormito» parla comunque di sonno. Una negazione
    /// libera nega la voce che viene subito dopo. Le parole di rischio non si negano mai: nel
    /// dubbio il messaggio si mostra (algoritmo.md, sezione 7).
    private static func negatedHits(_ hits: [RawHit], tokens: [StoryToken], lexicon: StoryLexicon) -> Set<Int> {
        var negated: Set<Int> = []
        func isTheme(_ hit: RawHit) -> Bool { lexicon.categories[hit.entry.category]?.group == StoryReading.themeGroup }

        for index in tokens.indices where lexicon.negations.contains(tokens[index].word) {
            let owner = hits
                .filter { $0.start == index && ![StoryLexicon.negationCategory, timeCategory].contains($0.entry.category) }
                .max { $0.length < $1.length }
            if let owner {
                for (k, hit) in hits.enumerated() where hit.start > index && hit.start < owner.end
                    && hit.entry.category != owner.entry.category && !alwaysCounting.contains(hit.entry.category) && !isTheme(hit) {
                    negated.insert(k)
                }
                continue
            }
            var target = index + 1
            var skipped = 0
            while skipped < 3, target < tokens.count, tokens[target].clause == tokens[index].clause,
                  skippable.contains(tokens[target].norm) {
                target += 1
                skipped += 1
            }
            guard target < tokens.count, tokens[target].clause == tokens[index].clause,
                  !concord.contains(tokens[target].word) else { continue }
            for (k, hit) in hits.enumerated() where hit.start == target && !alwaysCounting.contains(hit.entry.category) {
                negated.insert(k)
            }
        }
        return negated
    }
}

// MARK: - L'aiuto di Apple

/// La forma base delle parole di Apple («vidi» → «vedere»), quando il telefono ce l'ha. È un
/// modello che gira sul telefono: il testo non esce. Per l'italiano va scaricato da Apple una
/// volta; nel simulatore la richiesta non si chiude mai (algoritmo.md, sezione 9).
nonisolated enum StoryLemmas {
    static var isAvailable: Bool {
        NLTagger.availableTagSchemes(for: .word, language: .italian).contains(.lemma)
    }

    /// La forma base di ogni parola, indicizzata per dove comincia la parola nel testo.
    static func lemmas(in text: String) -> [String.Index: String] {
        let tagger = NLTagger(tagSchemes: [.lemma])
        tagger.string = text
        tagger.setLanguage(.italian, range: text.startIndex..<text.endIndex)
        var result: [String.Index: String] = [:]
        tagger.enumerateTags(in: text.startIndex..<text.endIndex, unit: .word, scheme: .lemma,
                             options: [.omitWhitespace, .omitPunctuation]) { tag, range in
            if let lemma = tag?.rawValue, !lemma.isEmpty { result[range.lowerBound] = lemma }
            return true
        }
        return result
    }
}

// MARK: - La lettura

/// Una voce del dizionario trovata nel racconto.
struct StoryHit: Identifiable {
    let id: Int
    let category: String
    let entry: String
    let isVerb: Bool
    /// Come l'ha scritto la persona.
    let words: String
    let tokens: Range<Int>
    let clause: Int
    let time: StoryTime
    /// Il suo pezzo di frase è al passato prossimo («ho avuto l'esame»): come impegno, è già passato.
    let pastTense: Bool
    let negated: Bool
    /// Riconosciuta grazie alla forma base di Apple.
    let viaLemma: Bool

    /// Vale per oggi, come impegno: non negata, di oggi, non già successa.
    var countsAsToday: Bool { !negated && time == .today && !pastTense }
    /// Vale per come sta oggi: tutto tranne quello di ieri. Anche stanotte, anche col passato
    /// prossimo («ho dormito male»), e anche nel pezzo di frase di domani: in «domani ho l'orale
    /// e sono in ansia» l'ansia è di adesso.
    var countsForMood: Bool { !negated && time != .past }
}

/// Quello che il lettore ha capito di un racconto.
struct StoryReading {
    struct Commitment {
        /// «l'esame», «il ripasso».
        let name: String
        /// Come l'ha scritto la persona.
        let words: String
        /// Per la preparazione: l'impegno importante di domani.
        let forTomorrow: String?
    }

    struct Theme {
        let id: String
        let name: String
        let hits: [StoryHit]
    }

    enum Clarity: String {
        case clear, scattered, vague

        var title: String {
            switch self {
            case .clear: "chiaro"
            case .scattered: "sparso"
            case .vague: "vago"
            }
        }
    }

    /// L'umore che si ricava dal testo, per quando il cursore è saltato.
    enum TextMood: String {
        case good, heavy, tense, mixed

        var title: String {
            switch self {
            case .good: "bene"
            case .heavy: "pesante"
            case .tense: "teso"
            case .mixed: "misto"
            }
        }
    }

    static let themeGroup = "temi"
    /// Il nome delle voci che dicono che oggi è importante senza dire cosa («oggi è il giorno»).
    static let genericImportantName = "il grande giorno"
    static let readingGroup = "lettura"

    let text: String
    let tokens: [StoryToken]
    /// Tutto quello che ha riconosciuto, anche negato, di ieri o di domani.
    let hits: [StoryHit]
    let usedLemmas: Bool

    let risk: [StoryHit]
    /// Parole di violenza: il motore le tratta come il rischio.
    let violence: [StoryHit]
    let grave: [StoryHit]
    let importantCommitment: Commitment?
    /// Gli impegni normali di oggi, uno per voce.
    let ordinaryCommitments: [StoryHit]
    let fullness: [StoryHit]
    let fatigue: [StoryHit]
    let tension: [StoryHit]
    let down: [StoryHit]
    let good: [StoryHit]
    let freeTime: [StoryHit]
    /// Oggi vuole muoversi («vorrei uscire a camminare»): l'obiettivo è di corpo.
    let movement: [StoryHit]
    /// Chi vedrà oggi, con le sue parole («un'amica», «Marta»).
    let peopleToSee: [String]
    let themes: [Theme]
    let clarity: Clarity
    let clarityReason: String

    private let lexicon: StoryLexicon

    init(text: String, tokens: [StoryToken], hits: [StoryHit], lexicon: StoryLexicon, usedLemmas: Bool) {
        self.text = text
        self.tokens = tokens
        self.hits = hits
        self.lexicon = lexicon
        self.usedLemmas = usedLemmas

        func named(_ category: String) -> [StoryHit] { hits.filter { $0.category == category } }

        risk = named(StoryReader.riskCategory)
        violence = named(StoryReader.violenceCategory)
        grave = named("grave").filter { !$0.negated }

        // Fra gli impegni di oggi vince quello col nome più preciso: «Oggi è il giorno della
        // laurea» è la laurea, non «il grande giorno».
        let important = named("impegno-importante")
        let importantToday = important.filter(\.countsAsToday)
        let preciseToday = importantToday.first {
            lexicon.displayName(of: $0.entry, in: $0.category) != StoryReading.genericImportantName
        }
        if let today = preciseToday ?? importantToday.first {
            importantCommitment = Commitment(name: lexicon.displayName(of: today.entry, in: today.category),
                                             words: today.words, forTomorrow: nil)
        } else if let tomorrow = important.first(where: { !$0.negated && $0.time == .tomorrow }),
                  let preparation = named("preparazione").first(where: \.countsAsToday) {
            importantCommitment = Commitment(name: lexicon.displayName(of: preparation.entry, in: preparation.category),
                                             words: preparation.words,
                                             forTomorrow: lexicon.displayName(of: tomorrow.entry, in: tomorrow.category))
        } else {
            importantCommitment = nil
        }

        var seen: Set<String> = []
        ordinaryCommitments = named("impegno-normale").filter { $0.countsAsToday && seen.insert($0.entry).inserted }
        fullness = named("pienezza").filter(\.countsAsToday)
        fatigue = named("fatica").filter(\.countsForMood)
        tension = named("tensione").filter(\.countsForMood)
        down = named("giu").filter(\.countsForMood)
        good = named("bene").filter(\.countsForMood)
        freeTime = named("tempo-libero").filter(\.countsAsToday)
        movement = named("movimento").filter(\.countsAsToday)
        peopleToSee = Self.people(in: hits, tokens: tokens)

        themes = lexicon.categories.values
            .filter { $0.group == Self.themeGroup }
            .compactMap { category in
                let found = hits.filter { $0.category == category.id && !$0.negated }
                return found.isEmpty ? nil : Theme(id: category.id, name: category.name, hits: found)
            }
            .sorted { $0.hits[0].tokens.lowerBound < $1.hits[0].tokens.lowerBound }

        let clarity = Self.clarity(tokens: tokens, hits: hits, lexicon: lexicon)
        self.clarity = clarity.0
        clarityReason = clarity.1
    }

    var isFullDay: Bool { !fullness.isEmpty || ordinaryCommitments.count >= 3 }

    var textMood: TextMood? {
        let isGood = !good.isEmpty
        let isHeavy = !fatigue.isEmpty || !down.isEmpty
        let isTense = !tension.isEmpty
        switch (isGood, isHeavy, isTense) {
        case (false, false, false): return nil
        case (true, false, false): return .good
        case (false, true, _): return .heavy
        case (false, false, true): return .tense
        default: return .mixed
        }
    }

    /// Se una voce conta, ciascuna a modo suo: le parole di rischio sempre; come sta, se non è
    /// di ieri; gli impegni e il tempo libero, se sono di oggi e non già passati; il resto, se
    /// non è negato.
    func counts(_ hit: StoryHit) -> Bool {
        let group = lexicon.categories[hit.category]?.group
        if StoryReader.alwaysCounting.contains(hit.category) { return true }
        if ["fatica", "tensione", "giu", "bene"].contains(hit.category) { return hit.countsForMood }
        if group == Self.readingGroup || group == Self.themeGroup || hit.category == "grave"
            || (hit.category == "persone-da-vedere" && !hit.isVerb) {
            return !hit.negated
        }
        return hit.countsAsToday
    }

    /// Le voci riconosciute che però oggi non contano: negate, di ieri, di domani, già successe.
    /// Temi, persone e parole di rischio restano fuori: valgono comunque.
    var notForToday: [StoryHit] {
        hits.filter { hit in
            guard let group = lexicon.categories[hit.category]?.group,
                  group != Self.readingGroup, group != Self.themeGroup,
                  !StoryReader.alwaysCounting.contains(hit.category), hit.category != "persone-da-vedere" else { return false }
            return !counts(hit)
        }
    }

    func categoryName(_ id: String) -> String { lexicon.categories[id]?.name ?? id }

    // MARK: - Persone da vedere

    private static let beforeName: Set<String> = ["di", "a", "da", "con", "il", "lo", "la", "l", "i", "gli", "le",
                                                  "un", "una", "uno", "mio", "mia", "miei", "mie", "col"]

    /// Un verbo di incontro più una persona, nello stesso pezzo di frase, oggi: «vedo
    /// un'amica», «pranzo con mia madre», «esco con Luca».
    private static func people(in hits: [StoryHit], tokens: [StoryToken]) -> [String] {
        var result: [String] = []
        let verbs = hits.filter { $0.isVerb && $0.countsAsToday }
        for verb in verbs {
            let persons = hits.filter { !$0.isVerb && $0.category == verb.category && $0.clause == verb.clause && !$0.negated }
            if !persons.isEmpty {
                result += persons.map(\.words)
                continue
            }
            // Un nome proprio subito dopo il verbo: «vedo Marta».
            var index = verb.tokens.upperBound
            while index < tokens.count, tokens[index].clause == verb.clause, beforeName.contains(tokens[index].norm) { index += 1 }
            if index < tokens.count, tokens[index].clause == verb.clause, !tokens[index].startsSentence,
               tokens[index].text.first?.isUppercase == true {
                result.append(tokens[index].text)
            }
        }
        var seen: Set<String> = []
        return result.filter { seen.insert($0).inserted }
    }

    // MARK: - Chiarezza

    private static let stopwords: Set<String> = [
        "il", "lo", "la", "i", "gli", "le", "l", "un", "uno", "una", "di", "a", "da", "in", "con", "su", "per", "tra",
        "fra", "del", "dello", "della", "dei", "degli", "delle", "al", "allo", "alla", "ai", "agli", "alle", "dal",
        "dallo", "dalla", "dai", "dagli", "dalle", "nel", "nello", "nella", "nei", "negli", "nelle", "sul", "sullo",
        "sulla", "sui", "sugli", "sulle", "col", "d", "io", "tu", "lui", "lei", "noi", "voi", "loro", "mi", "ti", "si",
        "ci", "vi", "ne", "me", "te", "se", "mio", "mia", "miei", "mie", "tuo", "tua", "suo", "sua", "ho", "hai",
        "ha", "abbiamo", "avete", "hanno", "sono", "sei", "e", "ed", "siamo", "siete", "era", "ero", "sto", "stai",
        "sta", "o", "ma", "pero", "poi", "che", "come", "quando", "perche", "anche", "pure", "quindi", "invece",
        "mentre", "non", "molto", "poco", "piu", "meno", "troppo", "tanto", "gia", "ancora", "sempre", "mai", "qui",
        "li", "cosi", "po", "tutto", "tutta", "tutti", "tutte", "questo", "questa", "quello", "quella", "c", "ce",
        // Verbi leggeri: da soli non dicono di cosa parla il racconto («mah, vediamo come va»).
        "va", "vado", "fa", "faccio", "fare", "essere", "stare", "andare", "avere", "devo", "deve", "dovrei",
        "posso", "puo", "potrei", "vediamo", "vedremo", "sembra", "credo", "direi", "speriamo"]

    /// Vago: fatto solo di parole vaghe, o troppo poco per capire. Sparso: tanti pezzi e
    /// nessuna cosa che torna in due. Chiaro: parla di qualcosa, anche in poche parole.
    private static func clarity(tokens: [StoryToken], hits: [StoryHit], lexicon: StoryLexicon) -> (Clarity, String) {
        let meaningful = hits.filter { !$0.isVerb && lexicon.categories[$0.category]?.group != readingGroup }
        // «Mi ammazzo dalle risate con Giulia» dice comunque delle cose: quei modi di dire spengono
        // il rischio, non il racconto.
        let readingCovered = Set(hits.filter {
            lexicon.categories[$0.category]?.group == readingGroup && $0.category != StoryReader.notRiskCategory
        }.flatMap { Array($0.tokens) })
        let content = tokens.indices.filter { index in
            let norm = tokens[index].norm
            return !readingCovered.contains(index) && !stopwords.contains(norm) && norm.count > 1
                && !norm.allSatisfy(\.isNumber)
        }

        if meaningful.isEmpty {
            if content.count <= 2 {
                let vagueWords = hits.filter { $0.category == "vago" }.map { "«\($0.words)»" }
                return (.vague, vagueWords.isEmpty ? "troppo poco per capire" : "solo parole vaghe, " + vagueWords.joined(separator: ", "))
            }
            return (.clear, "nessuna parola del dizionario, ma dice \(content.count) cose")
        }

        // Sparso: una frase sola che mette in fila quattro cose o più, e nessuna torna due volte
        // («il caffè, il lavoro, mia madre, le gomme, il film»).
        let contentClauses = Set(content.map { tokens[$0].clause } + meaningful.map { tokens[$0.tokens.lowerBound].clause })
        let clausesPerSentence = Dictionary(grouping: contentClauses) { clause in
            tokens.first { $0.clause == clause }?.sentence ?? 0
        }
        let longestList = clausesPerSentence.values.map(\.count).max() ?? 0
        var clausesPerCategory: [String: Set<Int>] = [:]
        for hit in meaningful { clausesPerCategory[hit.category, default: []].insert(hit.clause) }
        let categoriesInOrder = meaningful.map(\.category).reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }
        let prevailing = categoriesInOrder.filter { (clausesPerCategory[$0]?.count ?? 0) >= 2 }
        func names(_ ids: [String]) -> String {
            ids.map { (lexicon.categories[$0]?.name ?? $0).lowercased() }.joined(separator: " · ")
        }
        if longestList >= 4, prevailing.isEmpty {
            return (.scattered, "una frase mette in fila \(longestList) cose, nessuna torna due volte")
        }
        if !prevailing.isEmpty { return (.clear, "torna più volte: " + names(prevailing)) }
        return (.clear, "parla di: " + names(categoriesInOrder))
    }

    // MARK: - In parole

    /// Quello che ha capito, in frasi brevi: per il pannello di test e, più avanti, per il
    /// perché della scelta.
    var summary: [String] {
        func quoted(_ hits: [StoryHit]) -> String { hits.map { "«\($0.words)»" }.joined(separator: ", ") }
        var lines: [String] = []
        if !risk.isEmpty { lines.append("Parole di rischio: " + quoted(risk)) }
        if !violence.isEmpty { lines.append("Parole di violenza: " + quoted(violence)) }
        let harmless = hits.filter { $0.category == StoryReader.notRiskCategory }
        if !harmless.isEmpty { lines.append("Non è rischio: " + quoted(harmless)) }
        if !grave.isEmpty { lines.append("Fatto grave: " + quoted(grave)) }
        if let commitment = importantCommitment {
            if let tomorrow = commitment.forTomorrow {
                lines.append("Oggi c'è già: \(commitment.name), per \(tomorrow) di domani («\(commitment.words)»)")
            } else {
                lines.append("Oggi c'è già: \(commitment.name) («\(commitment.words)»)")
            }
        }
        if !fullness.isEmpty {
            lines.append("Giornata piena: " + quoted(fullness))
        } else if ordinaryCommitments.count >= 3 {
            lines.append("Giornata piena: \(ordinaryCommitments.count) impegni, " + quoted(ordinaryCommitments))
        } else if !ordinaryCommitments.isEmpty {
            lines.append("Impegni normali: " + quoted(ordinaryCommitments))
        }
        if !fatigue.isEmpty { lines.append("Fatica: " + quoted(fatigue)) }
        if !tension.isEmpty { lines.append("Tensione: " + quoted(tension)) }
        if !down.isEmpty { lines.append("Umore giù: " + quoted(down)) }
        if !good.isEmpty { lines.append("Umore buono: " + quoted(good)) }
        if let mood = textMood { lines.append("Umore dal testo: \(mood.title)") }
        if !freeTime.isEmpty { lines.append("Tempo libero: " + quoted(freeTime)) }
        if !movement.isEmpty { lines.append("Voglia di muoversi: " + quoted(movement)) }
        if !peopleToSee.isEmpty { lines.append("Vede oggi: " + peopleToSee.joined(separator: ", ")) }
        if !themes.isEmpty { lines.append("Di cosa parla: " + themes.map { $0.name.lowercased() }.joined(separator: ", ")) }
        lines.append("Racconto \(clarity.title): \(clarityReason)")
        let skipped = notForToday
        if !skipped.isEmpty {
            lines.append("Non conta per oggi: " + skipped.map { "«\($0.words)» (\(reason(for: $0)))" }.joined(separator: ", "))
        }
        if usedLemmas {
            lines.append("Con l'aiuto della forma base di Apple: " + quoted(hits.filter(\.viaLemma)))
        }
        return lines
    }

    func reason(for hit: StoryHit) -> String {
        if hit.negated { return "negata" }
        if hit.time != .today { return hit.time.title }
        if hit.pastTense { return "al passato" }
        return "oggi"
    }
}
