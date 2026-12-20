import Foundation

/// Metodo di autenticazione. `apple` è riservato: richiede Apple Developer Program
/// a pagamento, non ancora attivo (vedi decisione Fase 0). Per ora si usa `.local`/`.email`.
enum AuthMethod: String, Codable {
    case local
    case email
    case apple
}

/// I quattro colori d'umore, stesso significato in tutta l'app (design system sezione "Colori dell'umore").
/// L'ordine corrisponde a quello mostrato nelle schermate 4b/2c: Leggera, Pesante, Piena/troppo, Non saprei dire.
enum MoodColor: Int, Codable, CaseIterable {
    case leggero = 0
    case pesante = 1
    case pieno = 2
    case nonSaprei = 3
}

/// Tipo di testo libero registrato. `afterCheckIn` è previsto dalla specifica (sezione 2.6)
/// ma non ancora presente nel design consegnato — schema pronto, UI da definire più avanti.
enum MoodEntryType: String, Codable {
    case morningStory
    case eveningReflection
    case afterCheckIn
    case shieldReason
    /// Un pensiero del momento, fuori dai check-in (issue #14): colore del cursore e, se si
    /// vuole, qualche parola. Nessun limite al giorno. Colora la Home, **non** il calendario.
    case moment
}

/// Come è stato deciso l'obiettivo del giorno (specifica sezione 4 e 7).
enum GoalGenerationMode: String, Codable {
    case direct           // 3c — l'algoritmo scrive lui l'obiettivo
    case choice            // mai usato: la scelta fra 2-3 tipi è stata tolta (algoritmo.md, 7)
    case accommodation     // 10c — assecondamento di un impegno reale, nessun obiettivo extra
    case pause             // 10d — giorno di pausa
    case userWritten       // 3d, o cold start — scrive l'utente
}

/// Quanto è grande un obiettivo (Fase 9): tre misure, non minuti precisi (algoritmo.md).
enum GoalSize: String, Codable, CaseIterable {
    case tiny     // piccolissimo: fino a 5 minuti
    case small    // piccolo: fino a 15
    case larger   // più grande: fino a un'ora

    /// Dalla durata indicativa di una frase. Senza durata non si sa.
    init?(minutes: Int?) {
        guard let minutes else { return nil }
        switch minutes {
        case ...5: self = .tiny
        case ...15: self = .small
        default: self = .larger
        }
    }

    var title: String {
        switch self {
        case .tiny: "piccolissimo"
        case .small: "piccolo"
        case .larger: "più grande"
        }
    }
}

/// Da dove viene l'obiettivo del giorno (Fase 9). Serve a capire se la persona preferisce
/// tenere le proposte dell'app o scegliere da sé.
enum GoalSource: String, Codable {
    case appPhrase           // 3c: la frase l'ha scelta l'app
    case example             // 3d: uno dei due esempi pronti
    case typed               // 3d: scritto dalla persona
    case plannedLastEvening  // scelto la sera prima (onboarding fatto tardi, #21)
    case commitment          // «Oggi c'è già»: l'impegno del racconto (Fase 9, passo 8)

    /// Per l'esportazione.
    var title: String {
        switch self {
        case .appPhrase: "proposto dall'app"
        case .example: "preso dagli esempi"
        case .typed: "scritto da te"
        case .plannedLastEvening: "scelto la sera prima"
        case .commitment: "l'impegno della giornata"
        }
    }
}

/// La prima risposta dell'app al racconto del mattino, come si salva con l'obiettivo del giorno
/// (`DailyGoal.outcomeRaw`): la memoria la rilegge, per esempio per non riproporre la pausa, e
/// la Home ci distingue i giorni senza obiettivo. Le prime quattro c'erano già prima del motore;
/// le altre sono le risposte nuove della Fase 9.
enum CheckInOutcome: String, CaseIterable {
    case appWritesGoal    // 3c
    case userWritesGoal   // 3d
    case fullDay          // 10c — la giornata è già piena, nessun obiettivo
    case pauseDay         // 10d
    case pauseProposed    // la pausa proposta, presa o no: non torna per una settimana
    case commitment       // «Oggi c'è già»
    case grave            // un fatto grave
    case support          // parole di rischio o di violenza: il supporto
}
