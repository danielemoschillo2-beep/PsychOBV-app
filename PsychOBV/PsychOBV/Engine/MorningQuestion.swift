import Foundation

/// La domanda aperta del check-in del mattino. Cambia ogni giorno, così il check-in non
/// diventa una formula, ma **resta la stessa per tutta la giornata**: chi riapre l'app
/// alle undici ritrova la domanda di stamattina.
///
/// Regole (specifica, «Domande che cambiano»): aperte, non presuppongono uno stato
/// («Cosa ti preoccupa?» no), neutre rispetto al genere.
///
/// Elenco **di test**, da rivedere con la psicologa. L'`id` si salva con la risposta
/// (`MoodEntry.questionID`) e non va mai cambiato né riusato per un testo diverso:
/// serve a non mescolare nel tempo risposte a domande non confrontabili.
struct MorningQuestion: Equatable {
    let id: String
    let text: String

    static let all: [MorningQuestion] = [
        MorningQuestion(id: "in-testa-stamattina", text: "Cosa hai in testa stamattina?"),
        MorningQuestion(id: "partita-giornata", text: "Com'è partita la giornata?"),
        MorningQuestion(id: "cosa-ti-aspetta", text: "Cosa ti aspetta oggi?"),
        MorningQuestion(id: "risveglio", text: "Com'è stato il risveglio?"),
        MorningQuestion(id: "da-ieri", text: "Cosa porti con te da ieri?"),
        MorningQuestion(id: "da-dove-parti", text: "Da dove parti, stamattina?"),
        MorningQuestion(id: "cosa-raccontare", text: "Cosa ti va di raccontare?")
    ]

    /// Giorno di riferimento fisso: la rotazione dipende solo dalla data, non da quando
    /// è stata installata l'app, quindi è ripetibile nei test.
    private static let referenceDay: Date = {
        Calendar.current.date(from: DateComponents(year: 2026, month: 1, day: 1)) ?? .distantPast
    }()

    /// Domanda del giorno di `date` (giorno di calendario).
    static func forDay(_ date: Date, calendar: Calendar = .current) -> MorningQuestion {
        let start = calendar.startOfDay(for: date)
        let days = calendar.dateComponents([.day], from: referenceDay, to: start).day ?? 0
        let index = ((days % all.count) + all.count) % all.count
        return all[index]
    }

    static func withID(_ id: String?) -> MorningQuestion? {
        all.first { $0.id == id }
    }
}
