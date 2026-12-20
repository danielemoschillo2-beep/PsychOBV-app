import Foundation
import os

/// Il dizionario del lettore del racconto (`Resources/StoryLexicon.json`), pronto per cercare.
///
/// Il file è scritto per essere letto e corretto da una persona: gruppi, categorie, parole.
/// Qui ogni voce diventa una sequenza di parti da confrontare con le parole del racconto
/// (algoritmo.md, sezione 9):
/// - di regola si confronta la **radice** (il troncatore), così «stanca» trova «stanco»;
/// - quando la radice viene di tre lettere o meno si confronta la **parola intera**, più i
///   suoi superlativi: altrimenti «solito» prenderebbe «solo» e «sole», «marito» il «mare»,
///   «capo» il «capito», «noia» il «noi»;
/// - un «=» davanti alla voce vuol dire «solo questa forma» anche con una radice lunga
///   («=spesa», che altrimenti prenderebbe le «spese»).
///
/// Non tocca lo schermo (`nonisolated`), come le parole qui sotto: così il check-in lo carica in
/// sottofondo mentre la persona scrive (passo 8), invece che dopo «Avanti».
nonisolated struct StoryLexicon: Sendable {
    /// Come si riconosce una parola del racconto.
    enum Part: Equatable {
        case stem(String)
        case exact(String)
    }

    /// Una voce del dizionario, già spezzata in parti.
    struct Entry {
        /// Come sta nel dizionario, senza «=».
        let text: String
        let category: String
        /// Le voci di «verbi» (per ora solo in «Persone da vedere») si cercano a parte dalle altre.
        let isVerb: Bool
        let parts: [Part]

        /// Dove si risolvono le sovrapposizioni: dentro lo stesso posto vince la voce più lunga.
        var slot: String { isVerb ? category + "/verbi" : category }
    }

    struct Category {
        let id: String
        let name: String
        let group: String
        let isCautious: Bool
    }

    let categories: [String: Category]
    let entries: [Entry]
    /// Il nome da mostrare di una voce («esame» → «l'esame»), per categoria.
    let displayNames: [String: [String: String]]
    /// Le parole che dicono quando: «ieri» → passato.
    let timeMarkers: [String: StoryTime]
    /// Le negazioni, scritte con gli accenti: «né» sì, «ne» (il pronome) no.
    let negations: Set<String>
    /// Come si scrive in fretta: «nn» → «non». Si sostituiscono prima di leggere.
    let abbreviations: [String: String]

    /// Il dizionario dell'app, caricato una volta. Se il file manca o è rotto il lettore non
    /// riconosce niente, e nel dubbio il motore chiede: non si blocca nessuno.
    static let shared: StoryLexicon = {
        guard let url = Bundle.main.url(forResource: "StoryLexicon", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let lexicon = try? StoryLexicon(data: data) else {
            Logger(subsystem: "com.danielemoschillo.PsychOBV", category: "storyReader")
                .error("StoryLexicon.json non trovato o illeggibile")
            return StoryLexicon(categories: [:], entries: [], displayNames: [:], timeMarkers: [:], negations: [],
                                abbreviations: [:])
        }
        return lexicon
    }()

    // MARK: - Il file

    private struct File: Decodable {
        struct Group: Decodable {
            let id: String
            let cautela: Bool?
            let categorie: [FileCategory]
        }
        struct FileCategory: Decodable {
            let id: String
            let nome: String
            let parole: [String]
            let verbi: [String]?
            let nomi: [String: String]?
            let quando: [String: String]?
            let espansioni: [String: String]?
        }
        let gruppi: [Group]
    }

    init(data: Data) throws {
        let file = try JSONDecoder().decode(File.self, from: data)
        var categories: [String: Category] = [:]
        var entries: [Entry] = []
        var displayNames: [String: [String: String]] = [:]
        var timeMarkers: [String: StoryTime] = [:]
        var negations: Set<String> = []
        var abbreviations: [String: String] = [:]

        for group in file.gruppi {
            for category in group.categorie {
                categories[category.id] = Category(id: category.id, name: category.nome, group: group.id,
                                                   isCautious: group.cautela ?? false)
                if let expansions = category.espansioni {
                    for (short, full) in expansions { abbreviations[ItalianStemmer.normalize(short)] = full.lowercased() }
                    continue
                }
                for word in category.parole {
                    if let entry = Self.entry(word, category: category.id, isVerb: false) { entries.append(entry) }
                }
                for word in category.verbi ?? [] {
                    if let entry = Self.entry(word, category: category.id, isVerb: true) { entries.append(entry) }
                }
                if let names = category.nomi { displayNames[category.id] = names }
                for (word, when) in category.quando ?? [:] {
                    timeMarkers[ItalianStemmer.normalize(word)] = StoryTime(lexiconName: when)
                }
                if category.id == Self.negationCategory {
                    negations.formUnion(category.parole.map { $0.lowercased() })
                }
            }
        }
        self.init(categories: categories, entries: entries, displayNames: displayNames,
                  timeMarkers: timeMarkers, negations: negations, abbreviations: abbreviations)
    }

    private init(categories: [String: Category], entries: [Entry], displayNames: [String: [String: String]],
                 timeMarkers: [String: StoryTime], negations: Set<String>, abbreviations: [String: String]) {
        self.categories = categories
        self.entries = entries
        self.displayNames = displayNames
        self.timeMarkers = timeMarkers
        self.negations = negations
        self.abbreviations = abbreviations
    }

    static let negationCategory = "negazione"

    private static func entry(_ raw: String, category: String, isVerb: Bool) -> Entry? {
        let forcedExact = raw.hasPrefix("=")
        let text = forcedExact ? String(raw.dropFirst()) : raw
        let parts: [Part] = StoryTokenizer.words(in: text).map { word in
            let norm = ItalianStemmer.normalize(word)
            let stem = ItalianStemmer.stem(norm)
            return forcedExact || stem.count <= 3 ? .exact(norm) : .stem(stem)
        }
        guard !parts.isEmpty else { return nil }
        return Entry(text: text, category: category, isVerb: isVerb, parts: parts)
    }

    /// Il nome da mostrare: quello del dizionario se c'è, altrimenti la voce stessa.
    func displayName(of entry: String, in category: String) -> String {
        displayNames[category]?[entry] ?? entry
    }
}

// MARK: - Le parole del testo

/// Quando succede una cosa del racconto.
nonisolated enum StoryTime: String, Sendable {
    case past        // ieri, l'altro ieri
    case lastNight   // stanotte: conta per la fatica di oggi, non per gli impegni
    case today
    case tomorrow
    case later       // dopodomani, la settimana prossima: non prepara niente oggi

    init(lexiconName: String) {
        switch lexiconName {
        case "passato": self = .past
        case "notte": self = .lastNight
        case "domani": self = .tomorrow
        case "dopo": self = .later
        default: self = .today
        }
    }

    var title: String {
        switch self {
        case .past: "passato"
        case .lastNight: "stanotte"
        case .today: "oggi"
        case .tomorrow: "domani"
        case .later: "più avanti"
        }
    }
}

/// Una parola del racconto, con dove sta.
nonisolated struct StoryToken {
    /// Come l'ha scritta la persona.
    let text: String
    /// In minuscolo, con gli accenti e le abbreviazioni sciolte («nn» → «non»): per le parole
    /// che contano per come sono scritte, come «è» e «né».
    let word: String
    /// Minuscole e senza accenti.
    let norm: String
    let stem: String
    let range: Range<String.Index>
    /// Pezzo fra due segni di punteggiatura: un'espressione non li scavalca.
    let chunk: Int
    /// Frase, fino al punto.
    let sentence: Int
    let startsSentence: Bool
    /// Pezzo di frase: i pezzi si separano anche con «e», «ma», «poi». Ci pensa il lettore.
    var clause = 0
    /// La forma base di Apple («vidi» → «vedere»), normalizzata, quando c'è e cambia qualcosa.
    var lemma: String?
}

/// Spezza un testo in parole: lettere e cifre; apostrofi, trattini e punteggiatura separano.
/// «l'esame» → «l», «esame»; «un po' d'ansia» → «un», «po», «d», «ansia».
nonisolated enum StoryTokenizer {
    private static let sentenceEnds: Set<Character> = [".", "!", "?", "…", "\n"]

    static func tokens(of text: String, abbreviations: [String: String] = [:]) -> [StoryToken] {
        var tokens: [StoryToken] = []
        var chunk = 0
        var sentence = 0
        var sentenceHasWords = false
        var wordStart: String.Index?

        func closeWord(at end: String.Index) {
            guard let start = wordStart else { return }
            let written = String(text[start..<end])
            let word = abbreviations[ItalianStemmer.normalize(written)] ?? written.lowercased()
            let norm = ItalianStemmer.normalize(word)
            tokens.append(StoryToken(text: written, word: word, norm: norm, stem: ItalianStemmer.stem(norm),
                                     range: start..<end, chunk: chunk, sentence: sentence,
                                     startsSentence: !sentenceHasWords))
            sentenceHasWords = true
            wordStart = nil
        }

        var index = text.startIndex
        while index < text.endIndex {
            let character = text[index]
            if character.isLetter || character.isNumber {
                if wordStart == nil { wordStart = index }
            } else {
                closeWord(at: index)
                if sentenceEnds.contains(character) {
                    if sentenceHasWords { sentence += 1; chunk += 1 }
                    sentenceHasWords = false
                } else if !character.isWhitespace, !"'’‘`-".contains(character) {
                    chunk += 1
                }
            }
            index = text.index(after: index)
        }
        closeWord(at: text.endIndex)
        return tokens
    }

    /// Solo le parole, per le voci del dizionario.
    static func words(in text: String) -> [String] {
        tokens(of: text).map(\.text)
    }
}
