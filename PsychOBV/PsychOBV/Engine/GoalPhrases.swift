import CryptoKit
import Foundation

/// Le frasi-obiettivo del motore del mattino (Fase 9, passo 3): circa 120, in otto tipi, con le
/// etichette che servono a sceglierle. Sono contenuto dell'app, non dati della persona, e sono
/// tutte **da validare** con la psicologa.
///
/// Il file (`Resources/GoalPhrases.json`) è quello che Daniele segna sulla pagina «Parole e
/// frasi»: quando cambia, cambia solo lui, non il motore.
struct GoalPhrases {
    /// Quando si può fare. «Mattina» solo prima di mezzogiorno, «giorno» con la luce.
    enum Moment: String {
        case any = "qualsiasi"
        case morning = "mattina"
        case daylight = "giorno"
        case evening = "sera"
    }

    struct Phrase: Identifiable, Equatable {
        /// «corpo-01».
        let id: String
        /// Sempre lo stesso per la stessa frase: è il riferimento salvato con l'obiettivo del
        /// giorno, e così la memoria riconosce le frasi già date.
        let uuid: UUID
        let type: String
        let text: String
        /// Lo stesso obiettivo detto con altre parole, per quando torna: solo le frasi che tornano
        /// più spesso ne hanno (idea di Daniele, 29 settembre 2026).
        let variants: [String]
        let minutes: Int
        let moment: Moment
        /// Serve un'altra persona.
        let needsPerson: Bool
        /// Adatta ai giorni pesanti.
        let forHeavyDays: Bool
        /// Può diventare un'abitudine. Per ora il motore non la usa: la costanza non è ripetere
        /// gli stessi obiettivi (decisione di Daniele, 29 settembre 2026).
        let habit: Bool
        /// Di cosa parla il racconto quando questa frase gli sta bene accanto: le stesse parole
        /// dei segnali del lettore («lite», «tempo-libero», «sparso»…).
        let fitsNextTo: Set<String>

        var size: GoalSize { GoalSize(minutes: minutes) ?? .small }

        /// La frase e le sue varianti, nell'ordine in cui si usano quando l'obiettivo torna.
        var wordings: [String] { [text] + variants }
    }

    /// Gli otto tipi, nell'ordine del file: id e nome da mostrare («cura» → «Cura di sé»).
    let types: [(id: String, name: String)]
    let phrases: [Phrase]

    static let shared: GoalPhrases = {
        guard let url = Bundle.main.url(forResource: "GoalPhrases", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let phrases = try? GoalPhrases(data: data) else {
            assertionFailure("GoalPhrases.json non trovato o illeggibile")
            return GoalPhrases(types: [], phrases: [])
        }
        return phrases
    }()

    init(types: [(id: String, name: String)], phrases: [Phrase]) {
        self.types = types
        self.phrases = phrases
    }

    init(data: Data) throws {
        struct File: Decodable {
            struct Item: Decodable {
                let id: String
                let tipo: String
                let testo: String
                let varianti: [String]?
                let minuti: Int
                let momento: String
                let persona: Bool
                let pesante: Bool
                let abitudine: Bool
                let accanto: [String]
            }
            let frasi: [Item]
        }
        let file = try JSONDecoder().decode(File.self, from: data)
        // L'ordine dei tipi è quello del file: JSONDecoder non lo conserva, lo si rilegge a mano.
        let object = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        let names = object?["tipi"] as? [String: String] ?? [:]
        var order: [String] = []
        for item in file.frasi where !order.contains(item.tipo) { order.append(item.tipo) }
        types = order.map { ($0, names[$0] ?? $0) }
        phrases = file.frasi.map { item in
            Phrase(id: item.id, uuid: Self.uuid(for: item.id), type: item.tipo, text: item.testo,
                   variants: item.varianti ?? [], minutes: item.minuti,
                   moment: Moment(rawValue: item.momento) ?? .any, needsPerson: item.persona,
                   forHeavyDays: item.pesante, habit: item.abitudine, fitsNextTo: Set(item.accanto))
        }
    }

    func typeName(_ id: String) -> String {
        types.first { $0.id == id }?.name ?? id
    }

    func phrase(id: String) -> Phrase? {
        phrases.first { $0.id == id }
    }

    func phrase(uuid: UUID) -> Phrase? {
        phrases.first { $0.uuid == uuid }
    }

    /// Il tipo di un obiettivo salvato. Le frasi di prima della Fase 9 avevano quattro
    /// categorie con altri nomi (algoritmo.md, sezione 5).
    static func type(forCategory category: String) -> String {
        switch category {
        case "energia": "corpo"
        case "connessione": "persone"
        case "calma mentale": "calma"
        default: category
        }
    }

    /// Un identificativo fisso ricavato dal nome della frase: la stessa frase ha lo stesso
    /// identificativo su ogni telefono e a ogni versione del file.
    static func uuid(for id: String) -> UUID {
        var bytes = Array(SHA256.hash(data: Data(("PsychOBV.frase." + id).utf8)).prefix(16))
        bytes[6] = (bytes[6] & 0x0F) | 0x50   // versione 5: ricavato da un nome
        bytes[8] = (bytes[8] & 0x3F) | 0x80
        return UUID(uuid: (bytes[0], bytes[1], bytes[2], bytes[3], bytes[4], bytes[5], bytes[6], bytes[7],
                           bytes[8], bytes[9], bytes[10], bytes[11], bytes[12], bytes[13], bytes[14], bytes[15]))
    }
}
