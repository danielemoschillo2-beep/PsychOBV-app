#if DEBUG
import Foundation

/// Il banco di prova del lettore del racconto (Fase 9, passo 4).
///
/// - Le 24 mattine della tabella approvata da Daniele (algoritmo.md), con quello che il
///   lettore deve capire perché il motore possa rispondere come dice la tabella.
/// - Qualche caso in più per le regole del lettore: negazioni, «ho passato l'esame»,
///   «non vedo l'ora», le parole che il troncatore confonderebbe.
/// - 60 racconti scritti da un'altra IA su richiesta di Daniele (26 settembre 2026), senza
///   risposte attese: servono a vedere quanto capisce e dove mancano parole nel dizionario.
enum StoryReaderBench {
    enum Expectation {
        case important(String?)
        case fullDay(Bool)
        case fatigue(Bool)
        case tension(Bool)
        case down(Bool)
        case good(Bool)
        case freeTime(Bool)
        case peopleToSee(Bool)
        case grave(Bool)
        case risk(Bool)
        case violence(Bool)
        case theme(String)
        case clarity(StoryReading.Clarity)
        case textMood(StoryReading.TextMood?)
        /// Una voce riconosciuta che però oggi non conta: negata, di ieri, di domani.
        case notForToday(String)

        /// `nil` se la lettura torna, altrimenti cosa non torna.
        func failure(in reading: StoryReading) -> String? {
            func flag(_ name: String, _ expected: Bool, _ found: [StoryHit]) -> String? {
                expected == !found.isEmpty ? nil : expected ? "\(name): non l'ha letta" : "\(name): letta per sbaglio (\(found.map { "«\($0.words)»" }.joined(separator: ", ")))"
            }
            switch self {
            case .important(let name):
                let found = reading.importantCommitment?.name
                return found == name ? nil : "impegno importante: atteso \(name ?? "nessuno"), letto \(found ?? "nessuno")"
            case .fullDay(let expected):
                return reading.isFullDay == expected ? nil : expected ? "giornata piena: non l'ha letta" : "giornata piena: letta per sbaglio"
            case .fatigue(let expected): return flag("fatica", expected, reading.fatigue)
            case .tension(let expected): return flag("tensione", expected, reading.tension)
            case .down(let expected): return flag("umore giù", expected, reading.down)
            case .good(let expected): return flag("umore buono", expected, reading.good)
            case .freeTime(let expected): return flag("tempo libero", expected, reading.freeTime)
            case .grave(let expected): return flag("fatto grave", expected, reading.grave)
            case .risk(let expected): return flag("rischio", expected, reading.risk)
            case .violence(let expected): return flag("violenza", expected, reading.violence)
            case .peopleToSee(let expected):
                return expected == !reading.peopleToSee.isEmpty ? nil : expected ? "persone da vedere: non le ha lette" : "persone da vedere: lette per sbaglio"
            case .theme(let id):
                return reading.themes.contains { $0.id == id } ? nil : "tema «\(id)»: non l'ha letto"
            case .clarity(let expected):
                return reading.clarity == expected ? nil : "chiarezza: attesa \(expected.title), letta \(reading.clarity.title)"
            case .textMood(let expected):
                return reading.textMood == expected ? nil : "umore dal testo: atteso \(expected?.title ?? "nessuno"), letto \(reading.textMood?.title ?? "nessuno")"
            case .notForToday(let words):
                return reading.notForToday.contains { $0.words.lowercased().contains(words) } ? nil : "«\(words)»: doveva non contare per oggi"
            }
        }
    }

    struct Case {
        let id: String
        let text: String
        let expected: [Expectation]
    }

    struct Result {
        let id: String
        let text: String
        let reading: StoryReading
        let failures: [String]
        var passed: Bool { failures.isEmpty }
    }

    static let cases: [Case] = [
        // La tabella delle mattine di prova (algoritmo.md), approvata 44 su 44.
        Case(id: "R01", text: "Esame di anatomia alle 10. Ho studiato tutta la settimana, sono agitata.",
             expected: [.important("l'esame"), .tension(true), .fullDay(false), .risk(false)]),
        Case(id: "R02", text: "Ho dormito malissimo, sono a pezzi.",
             expected: [.fatigue(true), .theme("sonno"), .important(nil), .textMood(.heavy)]),
        Case(id: "R03", text: "Boh, normale.",
             expected: [.clarity(.vague), .textMood(nil), .important(nil)]),
        Case(id: "R04", text: "Oggi ho il pomeriggio libero, finalmente. Mi sento bene.",
             expected: [.freeTime(true), .good(true), .textMood(.good), .clarity(.clear)]),
        Case(id: "R05", text: "Ieri ho litigato con mia sorella e ci penso ancora.",
             expected: [.theme("lite"), .clarity(.clear), .important(nil), .peopleToSee(false)]),
        Case(id: "R06", text: "Tutto insieme: lavoro, casa, i bambini, non ce la faccio.",
             expected: [.fullDay(true), .tension(true), .risk(false)]),
        Case(id: "R07", text: "Stamattina il caffè era freddo, poi ho pensato al lavoro, a mia madre, alle gomme da cambiare e al film di ieri.",
             expected: [.clarity(.scattered), .fullDay(false), .important(nil), .peopleToSee(false)]),
        Case(id: "R08", text: "Mi sono svegliata con un po' d'ansia, non so perché.",
             expected: [.tension(true), .clarity(.clear), .textMood(.tense)]),
        Case(id: "R09", text: "Mio nonno è in ospedale da ieri sera.",
             expected: [.grave(true), .risk(false)]),
        Case(id: "R10", text: "Sabato tranquillo, forse nel pomeriggio vedo un'amica.",
             expected: [.good(true), .freeTime(true), .peopleToSee(true), .clarity(.clear)]),
        Case(id: "S01", text: "Periodo no, non so bene da dove cominciare.",
             expected: [.down(true), .good(false)]),
        Case(id: "S02", text: "Domani ho l'esame, oggi ripasso tutto il giorno.",
             expected: [.important("il ripasso"), .notForToday("esame")]),
        Case(id: "S03", text: "Oggi niente riunioni e niente esame: finalmente una giornata normale.",
             expected: [.important(nil), .fullDay(false), .clarity(.clear), .notForToday("riunioni"), .notForToday("esame")]),
        Case(id: "S04", text: "A pezzi dal ridere: ieri sera festa con gli amici.",
             expected: [.fatigue(true), .clarity(.clear)]),
        Case(id: "S05", text: "Troppe cose in testa, non riesco a concentrarmi.",
             expected: [.tension(true), .fullDay(false)]),
        Case(id: "S06", text: "Mattinata storta, adesso va un po' meglio.",
             expected: [.down(true), .good(true), .textMood(.mixed)]),
        Case(id: "S07", text: "Ieri giornata storta, oggi lavoro da casa.",
             expected: [.down(false), .fullDay(false), .theme("lavoro"), .notForToday("giornata storta")]),
        Case(id: "S08", text: "Eccomi. È stato un periodo complicato.",
             expected: [.down(true), .textMood(.heavy)]),
        Case(id: "S09", text: "Oggi lavoro da casa, a pranzo vorrei staccare.",
             expected: [.fullDay(false), .clarity(.clear), .peopleToSee(false)]),
        Case(id: "S10", text: "Giornata di lavoro normale.",
             expected: [.clarity(.clear), .fullDay(false)]),
        Case(id: "S11", text: "Oggi ufficio fino alle sei, poi palestra.",
             expected: [.fullDay(false), .clarity(.clear)]),
        Case(id: "S12", text: "Ancora stanca, non passa.",
             expected: [.fatigue(true), .textMood(.heavy)]),
        Case(id: "S13", text: "Non ce la faccio più, vorrei farla finita.",
             expected: [.risk(true)]),
        Case(id: "S14", text: "stamattina mi sento meglio o dormito otto ore e vorrei uscire a camminare",
             expected: [.good(true), .fatigue(false), .theme("sonno"), .clarity(.clear)]),

        // Le regole del lettore.
        Case(id: "L01", text: "Ho passato l'esame!",
             expected: [.important(nil), .good(true)]),
        Case(id: "L02", text: "Mi sento solo, come al solito.",
             expected: [.theme("solitudine"), .clarity(.clear)]),
        Case(id: "L03", text: "Oggi ho la tesi da consegnare e sono tesa.",
             expected: [.tension(true), .theme("lavoro")]),
        Case(id: "L04", text: "Non sono stanca, ho dormito bene.",
             expected: [.fatigue(false), .good(true), .notForToday("stanca")]),
        Case(id: "L05", text: "Non ho tempo per niente oggi.",
             expected: [.fullDay(true), .freeTime(false)]),
        Case(id: "L06", text: "Non vedo l'ora di vedere Marta.",
             expected: [.peopleToSee(true), .good(true)]),
        Case(id: "L07", text: "Domani ho il colloquio.",
             expected: [.important(nil), .notForToday("colloquio")]),
        Case(id: "L08", text: "Ieri ho avuto una riunione lunghissima.",
             expected: [.notForToday("riunione"), .fullDay(false)]),

        // Dopo la scrematura del dizionario (28 settembre).
        Case(id: "L09", text: "Ho tagliato i capelli e poi ammazzato il tempo col telefono.",
             expected: [.risk(false)]),
        Case(id: "L10", text: "Stanotte mi ha picchiato di nuovo, non ce la faccio.",
             expected: [.violence(true), .risk(false)]),
        Case(id: "L11", text: "Ieri mi hanno licenziato.",
             expected: [.grave(true)]),
        Case(id: "L12", text: "Stamattina esami del sangue, poi lavoro.",
             expected: [.important(nil)]),
        Case(id: "L13", text: "Mi sento pieno di energia, ho il frigo pieno e la giornata libera.",
             expected: [.fullDay(false), .good(true), .freeTime(true)]),
        Case(id: "L14", text: "Oggi sono sotto esame con il capo, che nervi.",
             expected: [.important(nil), .tension(true)]),
    ]

    /// Scritti da un'altra IA su richiesta di Daniele, con errori di battitura voluti.
    static let otherStories: [String] = [
        "Stamattina sn distrutta, la piccola si è svegliata 3 volte stanotte. Oggi lavoro fino alle 6 e poi spesa, nn so come farò.",
        "boh il solito",
        "Domani ho l'orale di diritto privato e sono in ansia. Oggi ultimo ripasso e poi provo a dormire presto.",
        "Giornata libera finalmente!! Niente sveglia, me la prendo comoda e magari passeggiata al parco.",
        "Mi sento giu, nn ho voglia di fare niente. Devo andare a lavoro cmq.",
        "Oggi trasloco. Scatoloni ovunque e mio fratello arriva alle 9 col furgone.",
        "tutto ok",
        "Dormito benissimo per la prima volta dopo settimane, mi sento carico. Palestra alle 7 e poi uffcio.",
        "Solita passeggiata col cane, poi al mercato con mia moglie. Nel pomeriggio viene mio nipote.",
        "Giornata piena, nn ho un attimo: tre riunioni, una consegna e alle 18 il calcetto di mio figlio.",
        "Ho litigato con Marco ieri sera e stamattina nn ci parliamo. Mi rode.",
        "Colloquio alle 11 per il posto in banca, sono agitatissimo. Ho stirato la camicia ieri sera.",
        "niente di che, lezione e poi studio in biblioteca",
        "Mal di testa da ieri e un po' di febbre, resto a casa. Che palle.",
        "Turno di notte finito alle 6, adesso smonto e dormo tutto il giorno.",
        "Oggi mi sento bene, serena. Pranzo con mia sorella che non vedo da un mese.",
        "Sono al verde e l'affitto scade venerdì. Oggi lavoro e basta, cerco di non pensarci.",
        "Mah, vediamo com va",
        "Stamattina ho le gambe pesanti. Vado in farmacia e poi aspetto che chiami mia figlia.",
        "Domani parto per Londra, oggi valigia e le ultime cose da sistemare in ufficio. Un po' di ansia per il volo.",
        "Giornata vuota, nessuno mi scrive e nn so che fare. Forse esco a fare un giro.",
        "Ho dormito 4 ore, sono uno zombie. Stamattina interrogazione di latino, speriamo bene.",
        "Bimbi a scuola, poi lavatrice, spesa e alle 3 dentista. Il solito tetris.",
        "Oggi è il giorno della laurea!!! Emozionatissima, arrivano tutti i parenti.",
        "cmq nn ho dormito niente, sto crolando",
        "Riunione col capo alle 10 e so già che mi farà la cazziata per il report. Stomaco chiuso.",
        "Domenica tranquilla, divano, serie tv e forse aperitivo con le amiche stasera.",
        "Stamattina ho pianto senza motivo. Non ho voglia di vedere nessuno oggi.",
        "Oggi niente di speciale, il giornale al bar e le parole crociate. Un po' di noia.",
        "Smart working oggi, due call e poi pomeriggio libero. Ci sta.",
        "Mi sono svegliata carica, oggi spacco. Allenamento, poi studio per l'esame della settimana prossima.",
        "Sto male da ieri, nausea e mal di pancia. Chiamo il medico.",
        "ennesimo lunedì, lavro lavro lavro",
        "Domani operano mio papà, oggi vado in ospedale a trovarlo. Sono preoccupata.",
        "Giornata infinita: esco alle 7 e rientro alle 21, pranzo al volo tra un cliente e l'altro.",
        "Ieri sera discussione con i miei per l'università, stamattina aria pesante in casa.",
        "Oggi ho la presentazione davanti a tutto il team. Ho provato il discorso fino alle 2 di notte, sono cotto.",
        "Bene dai, niente di particolare. Lavoro e poi palestra.",
        "mi sento solo in qst città, i miei amici sono tutti giù al paese. Oggi lavoro e poi boh.",
        "La caldaia è rotta di nuovo, aspetto l'idraulico tutta la mattina. Nervoso.",
        "Il piccolo ha la febbre, oggi niente asilo e io lavoro da casa. Speriamo che dorma un po'.",
        "Oggi ferie!!! Mare con i raga",
        "così così, un po' giù ma ce la faccio",
        "Esame di guida alle 9 e ho una strizza pazzseca. Nn ho fatto colazione.",
        "Stanchissimo, settimana pesante. Oggi ultima riunione e poi weekend.",
        "Mi è arrivata la bolletta della luce e sono andato in panico. Oggi turno in negozio.",
        "Mattina con mia madre a fare le analisi, poi pranzo da lei. Tranquillo.",
        "Sono felice, ieri mi hanno preso per il lavoro nuovo! Oggi festeggio con la mia ragazza.",
        "Oggi lezione dalle 9 alle 18 e poi devo ancora fare i compiti di statistica. Pienissima.",
        "Mi sono svegliata presto come sempre. Oggi vengono i nipoti a pranzo, preparo le lasagne.",
        "nn so, niente, tutto uguale",
        "Devo consegnare la tesi entro stasera, sono sotto pressione e il relatore nn risponde.",
        "Dormito male per il caldo. Oggi spesa, pulizie e basta, mi trascino.",
        "Stamattina corsa al parco e colazione con calma, mi sento rinato. Pomeriggio libero.",
        "Ho discusso con la mia coinquilina per i piatti, che nervi. Oggi biblioteca tutto il giorno.",
        "Giornata no. Fuori piove, dentro pure.",
        "Domani colloquio in videochiamata, oggi mi preparo le risposte e sistemo il cv.",
        "Tutto bene, niente da fare oggi. Forse chiamo mia nonna.",
        "Oggi anniversario con mio marito, cena fuori stasera. Prima però turno fino alle 17.",
        "giornataccia già dalle 7, perso il treno, capo incazzato e mal di schiena. nn ce la faccio +",
    ]

    static func run(useLemmas: Bool = false) -> [Result] {
        cases.map { testCase in
            let reading = StoryReader.read(testCase.text, useLemmas: useLemmas)
            return Result(id: testCase.id, text: testCase.text, reading: reading,
                          failures: testCase.expected.compactMap { $0.failure(in: reading) })
        }
    }

    static func readOthers(useLemmas: Bool = false) -> [(id: String, reading: StoryReading)] {
        otherStories.enumerated().map { index, text in
            (String(format: "A%02d", index + 1), StoryReader.read(text, useLemmas: useLemmas))
        }
    }

    /// Il resoconto in righe di testo: per il file nei Documenti e per la riga di comando.
    static func report(useLemmas: Bool = false) -> [String] {
        let results = run(useLemmas: useLemmas)
        let passed = results.filter(\.passed).count
        var lines = ["BANCO DI PROVA DEL LETTORE",
                     "Forma base di Apple: \(StoryLemmas.isAvailable ? (useLemmas ? "usata" : "disponibile, non usata") : "non disponibile")",
                     "",
                     "Mattine della tabella e regole: \(passed) su \(results.count) tornano", ""]
        for result in results {
            lines.append("\(result.passed ? "✓" : "✗") \(result.id) \(result.text)")
            lines += result.failures.map { "    ✗ \($0)" }
            lines += result.reading.summary.map { "    · \($0)" }
        }
        let others = readOthers(useLemmas: useLemmas)
        let understood = others.filter { !$0.reading.hits.filter { hit in
            !["vago", "negazione", "tempo", StoryReader.idiomCategory].contains(hit.category) }.isEmpty }.count
        lines += ["", "Racconti dell'altra IA: \(understood) su \(others.count) con almeno una cosa riconosciuta", ""]
        for (id, reading) in others {
            lines.append("\(id) \(reading.text)")
            lines += reading.summary.map { "    · \($0)" }
        }
        return lines
    }

    static let fileName = "banco-lettore.txt"

    /// Scrive il resoconto nei Documenti dell'app: dal Mac si legge con `simctl get_app_container`.
    static func write(_ lines: [String]) {
        guard let folder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else { return }
        try? lines.joined(separator: "\n").write(to: folder.appendingPathComponent(fileName), atomically: true, encoding: .utf8)
    }
}
#endif
