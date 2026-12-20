import Foundation

/// Il troncatore italiano: riduce una parola alla sua radice, così «stanca», «stanchi»,
/// «stanchissima» e «stanco» diventano la stessa cosa («stanc») e il dizionario non deve
/// elencare ogni forma.
///
/// È la regola pubblica di Snowball per l'italiano (snowballstem.org), più una regola nostra
/// per i superlativi. Deterministico, niente rete, niente modelli (algoritmo.md, sezione 9).
///
/// Lavora su parole già normalizzate con `normalize(_:)`: minuscole e senza accenti, perché
/// dal telefono si scrive spesso «giu» o «perche». Racconto e dizionario passano dalla stessa
/// strada, quindi si incontrano comunque.
nonisolated enum ItalianStemmer {
    private static let vowels: Set<Character> = ["a", "e", "i", "o", "u"]

    /// Minuscole, senza accenti, apostrofi tipografici resi semplici.
    static func normalize(_ word: String) -> String {
        word.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "it_IT"))
            .replacingOccurrences(of: "’", with: "'")
    }

    static func stem(_ input: String) -> String {
        var w = Array(normalize(input))
        guard w.count > 2 else { return String(w) }

        // «qu»: la u è una consonante. i e u fra due vocali: consonanti (in maiuscolo).
        for k in w.indices {
            if w[k] == "u", k > 0, w[k - 1] == "q" { w[k] = "U" }
        }
        for k in w.indices.dropFirst().dropLast() where (w[k] == "i" || w[k] == "u")
            && vowels.contains(w[k - 1]) && vowels.contains(w[k + 1]) {
            w[k] = Character(w[k].uppercased())
        }

        // Regola nostra: il superlativo torna alla parola normale e si riduce come lei
        // («stanchissima» → «stancho» → «stanc», «agitatissimo» → «agitato» → «agit»).
        let word = String(w)
        if let suffix = ["issimo", "issima", "issimi", "issime"].first(where: word.hasSuffix), w.count - suffix.count >= 3 {
            w = Array(w.dropLast(suffix.count)) + ["o"]
        }

        let rv = rvStart(w)
        let (r1, r2) = r1r2(w)

        w = step0(w, rv: rv)
        let before = w
        w = step1(w, rv: rv, r1: r1, r2: r2)
        if w == before { w = step2(w, rv: rv) }
        w = step3a(w, rv: rv)
        w = step3b(w, rv: rv)
        return finish(w)
    }

    // MARK: - Regioni


    private static func isVowel(_ c: Character) -> Bool { vowels.contains(c) }

    private static func rvStart(_ w: [Character]) -> Int {
        guard w.count >= 2 else { return w.count }
        if !isVowel(w[1]) {
            var k = 2
            while k < w.count, !isVowel(w[k]) { k += 1 }
            return min(k + 1, w.count)
        }
        if isVowel(w[0]) && isVowel(w[1]) {
            var k = 2
            while k < w.count, isVowel(w[k]) { k += 1 }
            return min(k + 1, w.count)
        }
        return min(3, w.count)
    }

    private static func r1r2(_ w: [Character]) -> (Int, Int) {
        func after(_ start: Int) -> Int {
            var k = start
            while k + 1 < w.count {
                if isVowel(w[k]) && !isVowel(w[k + 1]) { return k + 2 }
                k += 1
            }
            return w.count
        }
        let r1 = after(0)
        return (r1, after(r1))
    }

    private static func ends(_ w: [Character], _ s: String) -> Bool { String(w).hasSuffix(s) }

    /// Il suffisso più lungo fra quelli dati che finisce la parola.
    private static func longest(_ w: [Character], _ list: [String]) -> String? {
        list.filter { ends(w, $0) }.max { $0.count < $1.count }
    }

    // MARK: - Passi

    private static let pronouns = ["ci", "gli", "la", "le", "li", "lo", "mi", "ne", "si", "ti", "vi", "sene",
        "gliela", "gliele", "glieli", "glielo", "gliene", "mela", "mele", "meli", "melo", "mene", "tela",
        "tele", "teli", "telo", "tene", "cela", "cele", "celi", "celo", "cene", "vela", "vele", "veli", "velo", "vene"]

    private static func step0(_ w: [Character], rv: Int) -> [Character] {
        guard let p = longest(w, pronouns), w.count - p.count >= rv else { return w }
        let rest = Array(w.dropLast(p.count))
        if ends(rest, "ando") || ends(rest, "endo") { return rest }
        if ends(rest, "ar") || ends(rest, "er") || ends(rest, "ir") { return rest + ["e"] }
        return w
    }

    private static func step1(_ w: [Character], rv: Int, r1: Int, r2: Int) -> [Character] {
        func inR(_ s: String, _ region: Int) -> Bool { w.count - s.count >= region }
        let groups: [(list: [String], action: (String) -> [Character]?)] = [
            (["anza", "anze", "ico", "ici", "ica", "ice", "iche", "ichi", "ismo", "ismi", "abile", "abili", "ibile",
              "ibili", "ista", "iste", "isti", "oso", "osi", "osa", "ose", "mente", "atrice",
              "atrici", "ante", "anti"], { s in inR(s, r2) ? Array(w.dropLast(s.count)) : nil }),
            (["azione", "azioni", "atore", "atori"], { s in
                guard inR(s, r2) else { return nil }
                var out = Array(w.dropLast(s.count))
                if ends(out, "ic"), out.count - 2 >= r2 { out.removeLast(2) }
                return out }),
            (["logia", "logie"], { s in inR(s, r2) ? Array(w.dropLast(s.count)) + Array("log") : nil }),
            (["uzione", "uzioni", "usione", "usioni"], { s in inR(s, r2) ? Array(w.dropLast(s.count)) + ["u"] : nil }),
            (["enza", "enze"], { s in inR(s, r2) ? Array(w.dropLast(s.count)) + Array("ente") : nil }),
            (["amento", "amenti", "imento", "imenti"], { s in inR(s, rv) ? Array(w.dropLast(s.count)) : nil }),
            (["amente"], { s in
                guard inR(s, r1) else { return nil }
                var out = Array(w.dropLast(s.count))
                if ends(out, "iv"), out.count - 2 >= r2 {
                    out.removeLast(2)
                    if ends(out, "at"), out.count - 2 >= r2 { out.removeLast(2) }
                } else if let p = ["os", "ic", "abil"].first(where: { ends(out, $0) }), out.count - p.count >= r2 {
                    out.removeLast(p.count)
                }
                return out }),
            (["ita"], { s in
                guard inR(s, r2) else { return nil }
                var out = Array(w.dropLast(s.count))
                if let p = ["abil", "ic", "iv"].first(where: { ends(out, $0) }), out.count - p.count >= r2 { out.removeLast(p.count) }
                return out }),
            (["ivo", "ivi", "iva", "ive"], { s in
                guard inR(s, r2) else { return nil }
                var out = Array(w.dropLast(s.count))
                if ends(out, "at"), out.count - 2 >= r2 {
                    out.removeLast(2)
                    if ends(out, "ic"), out.count - 2 >= r2 { out.removeLast(2) }
                }
                return out }),
        ]
        // Il suffisso più lungo fra tutti i gruppi decide.
        let candidates = groups.flatMap { g in g.list.filter { ends(w, $0) }.map { ($0, g.action) } }
        guard let (suffix, action) = candidates.max(by: { $0.0.count < $1.0.count }) else { return w }
        return action(suffix) ?? w
    }

    private static let verbSuffixes = ["ammo", "ando", "ano", "are", "arono", "asse", "assero", "assi", "assimo",
        "ata", "ate", "ati", "ato", "ava", "avamo", "avano", "avate", "avi", "avo", "emmo", "enda", "ende", "endi",
        "endo", "erai", "eranno", "ere", "erebbe", "erebbero", "erei", "eremmo", "eremo", "ereste", "eresti",
        "erete", "erono", "essero", "ete", "eva", "evamo", "evano", "evate", "evi", "evo", "Yamo", "iamo",
        "immo", "irai", "iranno", "ire", "irebbe", "irebbero", "irei", "iremmo", "iremo", "ireste", "iresti",
        "irete", "irono", "isca", "iscano", "isce", "isci", "isco", "iscono", "issero", "ita", "ite", "iti",
        "ito", "iva", "ivamo", "ivano", "ivate", "ivi", "ivo", "ono", "uta", "ute", "uti", "uto", "ar", "ir"]

    private static func step2(_ w: [Character], rv: Int) -> [Character] {
        guard let s = longest(w, verbSuffixes), w.count - s.count >= rv else { return w }
        return Array(w.dropLast(s.count))
    }

    private static func step3a(_ w: [Character], rv: Int) -> [Character] {
        guard let last = w.last, "aeio".contains(last), w.count - 1 >= rv else { return w }
        var out = Array(w.dropLast())
        if out.last == "i", out.count - 1 >= rv { out.removeLast() }
        return out
    }

    private static func step3b(_ w: [Character], rv: Int) -> [Character] {
        if (ends(w, "ch") || ends(w, "gh")), w.count - 2 >= rv { return Array(w.dropLast()) }
        return w
    }

    private static func finish(_ w: [Character]) -> String { String(w).lowercased() }
}
