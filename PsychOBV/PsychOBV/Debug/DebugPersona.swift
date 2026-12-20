#if DEBUG
import Foundation

/// Generatore di numeri casuali con seme fisso (SplitMix64): la stessa persona con lo stesso
/// numero di giorni produce **sempre lo stesso storico**. Un test che fallisce si può rifare
/// identico.
struct SeededRandom: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) { state = seed }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    mutating func chance(_ probability: Double) -> Bool {
        Double.random(in: 0..<1, using: &self) < probability
    }
}

/// Come è andato un giorno simulato.
struct SimulatedDay {
    var checkedIn: Bool          // ha aperto l'app e raccontato la mattina
    var mode: GoalGenerationMode
    var completed: Bool
    var morningColor: MoodColor
    var eveningColor: MoodColor? // nil = nessuna riflessione serale
    var usedShield: Bool         // giorno saltato, coperto dallo scudo dopo averne scritto il motivo
}

/// Un modo di usare l'app. Non sono persone vere né profili clinici: sono andamenti
/// tipici, abbastanza diversi da mettere alla prova serie, scudi, pause e colori.
enum DebugPersona: String, CaseIterable, Identifiable {
    case nuova
    case costante
    case discontinua
    case inPeggioramento
    case inMiglioramento
    case giornatePiene

    var id: String { rawValue }

    var title: String {
        switch self {
        case .nuova: "Nuova"
        case .costante: "Costante"
        case .discontinua: "Discontinua"
        case .inPeggioramento: "In peggioramento"
        case .inMiglioramento: "In miglioramento"
        case .giornatePiene: "Giornate piene"
        }
    }

    var summary: String {
        switch self {
        case .nuova: "Onboarding fatto ieri sera, nessun giorno alle spalle. Ignora il numero di giorni."
        case .costante: "Quasi ogni giorno, umore per lo più leggero, serie lunga."
        case .discontinua: "Salta a gruppi, a volte usa lo scudo. Serie che si spezza."
        case .inPeggioramento: "Parte bene, poi umore più pesante, meno obiettivi fatti, più salti."
        case .inMiglioramento: "L'opposto: parte faticosa e si assesta."
        case .giornatePiene: "Molti giorni pieni di impegni in cui l'app non dà obiettivi."
        }
    }

    var initialMood: MoodColor {
        switch self {
        case .nuova, .costante, .inPeggioramento: .leggero
        case .discontinua: .nonSaprei
        case .inMiglioramento: .pesante
        case .giornatePiene: .pieno
        }
    }

    /// Domenica = 1 ... sabato = 7, come `User.pauseWeekday`.
    var pauseWeekday: Int? {
        switch self {
        case .giornatePiene: nil
        case .discontinua: 7
        default: 1
        }
    }

    var freeTimeLevel: Int {
        switch self {
        case .giornatePiene: 0
        case .discontinua, .inPeggioramento: 1
        case .nuova, .inMiglioramento: 2
        case .costante: 3
        }
    }

    /// Simula il giorno `index` (0 = il più vecchio) su `total`.
    func simulate(index: Int, total: Int, isPauseWeekday: Bool, previousSkipped: Bool,
                  rng: inout SeededRandom) -> SimulatedDay {
        // 0 all'inizio dello storico, 1 alla fine: serve agli andamenti che cambiano.
        let progress = total > 1 ? Double(index) / Double(total - 1) : 1
        let p = parameters(progress: progress, previousSkipped: previousSkipped)

        let morning = Self.pickColor(weights: p.moodWeights, rng: &rng)

        if isPauseWeekday {
            return SimulatedDay(checkedIn: rng.chance(0.5), mode: .pause, completed: false,
                                morningColor: morning, eveningColor: nil, usedShield: false)
        }

        if rng.chance(p.skip) {
            return SimulatedDay(checkedIn: false, mode: .userWritten, completed: false,
                                morningColor: morning, eveningColor: nil,
                                usedShield: rng.chance(p.shieldWhenSkipping))
        }

        let mode: GoalGenerationMode
        if rng.chance(p.fullDay) {
            mode = .accommodation
        } else {
            mode = rng.chance(0.2) ? .userWritten : .direct
        }

        let completed = mode != .accommodation && rng.chance(p.completion)
        let evening = rng.chance(p.evening) ? Self.pickColor(weights: p.moodWeights, rng: &rng) : nil

        return SimulatedDay(checkedIn: true, mode: mode, completed: completed,
                            morningColor: morning, eveningColor: evening, usedShield: false)
    }

    private struct Parameters {
        var moodWeights: [Double]   // leggero, pesante, pieno, non saprei
        var skip: Double
        var completion: Double
        var fullDay: Double
        var evening: Double
        var shieldWhenSkipping: Double
    }

    private func parameters(progress t: Double, previousSkipped: Bool) -> Parameters {
        let good: [Double] = [6, 1, 1, 2]
        let bad: [Double] = [1, 5, 3, 1]

        switch self {
        case .nuova, .costante:
            return Parameters(moodWeights: good, skip: 0.04, completion: 0.9,
                              fullDay: 0.08, evening: 0.8, shieldWhenSkipping: 0.7)
        case .discontinua:
            // I salti arrivano a gruppi: dopo un giorno saltato è più facile saltarne un altro.
            return Parameters(moodWeights: [3, 2, 2, 3], skip: previousSkipped ? 0.6 : 0.2,
                              completion: 0.55, fullDay: 0.1, evening: 0.4, shieldWhenSkipping: 0.5)
        case .inPeggioramento:
            return Parameters(moodWeights: Self.mix(good, bad, t), skip: Self.lerp(0.02, 0.35, t),
                              completion: Self.lerp(0.85, 0.35, t), fullDay: Self.lerp(0.05, 0.25, t),
                              evening: Self.lerp(0.8, 0.3, t), shieldWhenSkipping: 0.3)
        case .inMiglioramento:
            return Parameters(moodWeights: Self.mix(bad, good, t), skip: Self.lerp(0.35, 0.03, t),
                              completion: Self.lerp(0.35, 0.85, t), fullDay: Self.lerp(0.2, 0.08, t),
                              evening: Self.lerp(0.3, 0.8, t), shieldWhenSkipping: 0.5)
        case .giornatePiene:
            return Parameters(moodWeights: [2, 1, 6, 1], skip: 0.08, completion: 0.7,
                              fullDay: 0.45, evening: 0.5, shieldWhenSkipping: 0.4)
        }
    }

    private static func lerp(_ a: Double, _ b: Double, _ t: Double) -> Double { a + (b - a) * t }

    private static func mix(_ a: [Double], _ b: [Double], _ t: Double) -> [Double] {
        zip(a, b).map { lerp($0, $1, t) }
    }

    private static func pickColor(weights: [Double], rng: inout SeededRandom) -> MoodColor {
        let total = weights.reduce(0, +)
        var roll = Double.random(in: 0..<total, using: &rng)
        for (index, weight) in weights.enumerated() {
            if roll < weight { return MoodColor(rawValue: index) ?? .nonSaprei }
            roll -= weight
        }
        return .nonSaprei
    }

    // MARK: - Testi finti

    /// Racconti del mattino inventati, uno per tono. Forma neutra, nessun dettaglio clinico.
    static func morningStory(for color: MoodColor, mode: GoalGenerationMode, rng: inout SeededRandom) -> String {
        if mode == .accommodation {
            return [
                "Oggi ho una riunione alle nove, poi la consegna del progetto e la sera una cena di lavoro.",
                "Giornata lunga: visita dal medico al mattino, turno fino a tardi, poi il trasloco da finire.",
                "Esame nel pomeriggio e prima una presentazione, non ho un buco libero."
            ].randomElement(using: &rng)!
        }
        let pool: [String]
        switch color {
        case .leggero:
            pool = ["Ho dormito bene e ho voglia di fare qualcosa di diverso oggi.",
                    "Risveglio con calma, il tempo è bello e la giornata sembra tranquilla.",
                    "Stamattina ho fatto colazione con calma, mi sento abbastanza in pace."]
        case .pesante:
            pool = ["Faccio fatica ad alzarmi, tutto mi sembra lento e senza voglia.",
                    "Ho dormito poco e male, oggi non ho molta energia per niente.",
                    "Mi sento giù, vorrei restare a letto e non vedere nessuno."]
        case .pieno:
            pool = ["Ho mille cose in testa e non so da dove cominciare, che agitazione.",
                    "Troppe cose da fare oggi, sento già la pressione di tutto quanto.",
                    "Già al risveglio ho l'ansia per le cose da sistemare."]
        case .nonSaprei:
            pool = ["Non so bene come mi sento, una giornata normale credo.",
                    "Né bene né male, vediamo come va.",
                    "Solita mattina, niente di particolare da dire."]
        }
        return pool.randomElement(using: &rng)!
    }

    static func eveningReflection(for color: MoodColor, rng: inout SeededRandom) -> String {
        let pool: [String]
        switch color {
        case .leggero: pool = ["Giornata tranquilla, mi piace come è andata.", "Bene, ho fatto una passeggiata."]
        case .pesante: pool = ["Stanchezza, ho fatto il minimo.", "Giornata lenta e un po' triste."]
        case .pieno: pool = ["Troppe cose, arrivo a sera senza forze.", "Sempre di corsa, neanche un attimo di pausa."]
        case .nonSaprei: pool = ["Così così.", "Non saprei, normale."]
        }
        return pool.randomElement(using: &rng)!
    }

    static let shieldReasons = [
        "Ieri ero fuori tutto il giorno e non ci ho pensato.",
        "Stavo male, giornata passata a letto.",
        "Giornata storta, non avevo la testa."
    ]

    static let userWrittenGoals = [
        "Chiamare mia sorella",
        "Uscire a prendere aria dieci minuti",
        "Sistemare la scrivania",
        "Leggere qualche pagina prima di dormire"
    ]
}
#endif
