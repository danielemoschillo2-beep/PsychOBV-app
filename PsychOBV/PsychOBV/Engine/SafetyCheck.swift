import Foundation

/// La rete di sicurezza (Fase 10, 30 settembre 2026).
///
/// Ogni testo che la persona scrive o detta di sé passa di qui: il racconto del mattino (dentro
/// il motore), le parole della sera, i pensieri del momento, la riga di «Cosa è successo?». Se ci
/// sono parole di rischio o di violenza, subito dopo il salvataggio si apre la pagina di supporto,
/// con le tre cose di Parliamone. Il testo si salva comunque, come sempre; quello buttato via con
/// «Lascia stare» o «Chiudi» non si legge.
///
/// Stesso lettore e stesso dizionario del mattino: una frase fa scattare il supporto dappertutto o
/// da nessuna parte. Le regole (algoritmo.md, sezioni 7, 11 e 16):
/// - nessuna negazione spegne il rischio: «non voglio morire» lo fa scattare, nel dubbio si mostra;
/// - lo spengono solo i modi di dire della lista «Non è rischio» («mi ammazzo dalle risate»).
///
/// Le liste sono provvisorie: quelle vere si fanno con la psicologa. Il banco di prova è
/// `Debug/SafetyBench.swift`.
enum SafetyCheck {
    /// Le parole di rischio e di violenza del testo, come le ha scritte la persona. Vuoto se non
    /// ce ne sono.
    static func alarms(in text: String?) -> [StoryHit] {
        guard let text, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return [] }
        let reading = StoryReader.read(text)
        return reading.risk + reading.violence
    }

    static func needsSupport(_ text: String?) -> Bool {
        !alarms(in: text).isEmpty
    }

    /// Il perché del supporto, per il giorno salvato e l'esportazione: «Parole di rischio nella
    /// riga di «Cosa è successo?» («…»): …».
    static func reason(for alarms: [StoryHit], in place: String) -> String {
        let kind = alarms.contains { $0.category == StoryReader.riskCategory } ? "rischio" : "violenza"
        let words = alarms.map { "«\($0.words)»" }.joined(separator: ", ")
        return "Parole di \(kind) \(place) (\(words)): niente obiettivo, un messaggio di supporto con Parliamone a un tocco."
    }
}
