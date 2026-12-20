import Foundation

/// Il cursore «Come ti senti?» (3b), sul modello dello stato d'animo dell'app Salute.
///
/// Il valore va da 0 (molto pesante) a 1 (molto bene). **Non si mostra mai come numero**:
/// la persona vede solo una parola e un colore (specifica: nessuna scala visibile, nessun
/// punteggio sull'umore). Il numero serve all'algoritmo, per vedere come cambia nel tempo.
///
/// «Piena, troppo» non sta su questa linea: è tensione, non tristezza. Non esce dal cursore
/// e continua ad arrivare dal testo e dalla sera.
enum MoodScale {
    enum Band: Int, CaseIterable {
        case moltoPesante, pesante, neutra, bene, moltoBene

        /// Copy **di test**.
        var title: String {
            switch self {
            case .moltoPesante: "Molto pesante"
            case .pesante: "Pesante"
            case .neutra: "Né su né giù"
            case .bene: "Bene"
            case .moltoBene: "Molto bene"
            }
        }
    }

    static func band(for value: Double) -> Band {
        let clamped = min(max(value, 0), 1)
        return Band(rawValue: min(Int(clamped * 5), 4)) ?? .neutra
    }

    /// Un punto del cursore che dà quel colore, quando si ha solo il colore e non la posizione
    /// (profili creati prima che l'onboarding salvasse anche la posizione).
    static func typicalValue(for mood: MoodColor) -> Double? {
        switch mood {
        case .leggero: 0.8
        case .pesante: 0.2
        case .nonSaprei: 0.5
        case .pieno: nil   // «Piena, troppo» non sta sulla linea
        }
    }

    /// Il colore d'umore corrispondente, per la Home e per lo storico.
    static func moodColor(for value: Double) -> MoodColor {
        switch value {
        case ..<0.4: .pesante
        case ..<0.6: .nonSaprei
        default: .leggero
        }
    }
}
