#if DEBUG
import Foundation

/// Niente cibo e niente spese in nessuna frase (algoritmo.md, versione 1.0, decisione 5, 4 novembre
/// 2026). È una regola sul contenuto del file, non sul motore: questo controllo la tiene ferma
/// quando le frasi cambiano. Guarda la frase e le sue varianti, parola per parola.
///
/// Le bevande restano (una tazza di qualcosa di caldo, un bicchiere d'acqua: scelto da Daniele),
/// e «pranzo» come ora del giorno anche. Le parole qui sotto, invece, non devono tornare. Provato
/// sulle sedici frasi riscritte il 4 novembre: le loro versioni vecchie cadono tutte.
enum PhraseContentBench {
    /// Inizi di parola: «mangi» prende «mangia», «mangiare», «mangiato».
    static let stems = [
        // cibo
        "mangi", "cibo", "cibi", "cucin", "ricett", "spuntin", "merend", "biscott", "gelat", "cioccol",
        "frutt", "verdur", "pizz", "aperitiv", "snack", "colazion", "dolcett", "assaggi",
        // spese
        "compr", "acquist", "negozi", "shopping", "spend", "sold", "prenot", "abbonament", "bigliett",
        "ristorant", "muse", "cinema", "teatr", "concert", "bollett",
    ]
    /// Parole intere, dove l'inizio sbaglierebbe («spesa» sì, «spesso» no).
    static let words: Set<String> = ["bar", "pub", "euro", "pane", "torta", "torte", "cena", "cenare",
                                     "pasto", "pasti", "spesa", "paga", "pagare"]

    struct Failure {
        let id: String
        let text: String
        let words: [String]
    }

    static func run(phrases: GoalPhrases? = nil) -> (checked: Int, failures: [Failure]) {
        let phrases = phrases ?? .shared
        var checked = 0
        var failures: [Failure] = []
        for phrase in phrases.phrases {
            for text in phrase.wordings {
                checked += 1
                let found = forbidden(in: text)
                if !found.isEmpty { failures.append(Failure(id: phrase.id, text: text, words: found)) }
            }
        }
        return (checked, failures)
    }

    static func forbidden(in text: String) -> [String] {
        text.lowercased()
            .split { !$0.isLetter }
            .map(String.init)
            .filter { word in words.contains(word) || stems.contains { word.hasPrefix($0) } }
    }

    static func report() -> [String] {
        let result = run()
        var lines = ["Frasi senza cibo né spese: \(result.checked - result.failures.count) su \(result.checked)"]
        lines += result.failures.map { "    ✗ \($0.id) «\($0.text)»: \($0.words.joined(separator: ", "))" }
        return lines
    }
}
#endif
