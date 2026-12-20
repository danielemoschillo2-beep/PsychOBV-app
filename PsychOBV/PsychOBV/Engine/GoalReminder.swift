import Foundation
import SwiftData

/// Il promemoria dell'obiettivo durante il giorno (issue #37, scelte di Daniele a pop-up,
/// 13 ottobre 2026). Una notifica sola, che ricorda l'obiettivo di oggi a chi non l'ha ancora
/// segnato. Mai il testo dell'obiettivo: sulla schermata bloccata lo leggerebbe chiunque.
///
/// Qui c'è solo la regola, senza schermate né notifiche: dato l'obiettivo e l'ora del check-in,
/// dice **quando** arriva, oppure che oggi non arriva. Stessi dati, stessa risposta.
///
/// - Solo i giorni con un obiettivo vero (3c, 3d). Niente nei giorni di pausa, nelle giornate già
///   piene, nei giorni di supporto e dei fatti gravi (non hanno un obiettivo), e niente con
///   «Oggi c'è già»: l'impegno lo si ha già in testa, un messaggio in più peserebbe.
/// - L'ora segue il momento della frase: «mattina» alle 10:30, «giorno» alle 15:00, «sera» alle
///   18:30. Le frasi senza momento e gli obiettivi scritti dalla persona arrivano all'ora della
///   riga «Durante il giorno» (16:00 di partenza).
/// - Mai prima di due ore dal check-in: se l'ora è già passata, o troppo vicina, arriva due ore
///   dopo. Ma mai a meno di un'ora dal promemoria della sera, e per «mattina» mai dopo mezzogiorno:
///   in quei casi oggi non arriva.
/// - «sera» arriva comunque un'ora prima del promemoria della sera, se la sera è presto.
enum GoalReminder {
    nonisolated static let morningSlot = 10 * 60 + 30
    nonisolated static let daylightSlot = 15 * 60
    nonisolated static let eveningSlot = 18 * 60 + 30
    /// La riga «Durante il giorno», di partenza.
    nonisolated static let defaultMinutes = 16 * 60
    /// Gli obiettivi «mattina» sono da fare prima di mezzogiorno.
    nonisolated static let morningLimit = 12 * 60
    nonisolated static let afterCheckIn: TimeInterval = 2 * 3600
    nonisolated static let beforeEvening: TimeInterval = 3600

    /// Quando arriva il promemoria, nell'orologio del check-in. `nil`: oggi niente.
    ///
    /// - Parameters:
    ///   - moment: il momento della frase dell'app; `nil` per gli obiettivi scritti dalla persona.
    ///   - checkIn: quando è stato scelto l'obiettivo.
    ///   - dayMinutes: l'ora della riga «Durante il giorno», in minuti dalla mezzanotte.
    ///   - eveningMinutes: l'ora del promemoria della sera.
    nonisolated static func fireDate(moment: GoalPhrases.Moment?, checkIn: Date, dayMinutes: Int,
                                     eveningMinutes: Int, calendar: Calendar = .current) -> Date? {
        // Il giorno dell'app: un check-in all'una di notte è ancora di ieri, e la sua sera è passata.
        let day = AppClock.day(of: checkIn, calendar: calendar)
        func at(_ minutes: Int) -> Date? {
            calendar.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: day)
        }
        guard let evening = at(eveningMinutes) else { return nil }
        let limit = evening.addingTimeInterval(-beforeEvening)

        let slotMinutes = switch moment {
        case .morning: morningSlot
        case .daylight: daylightSlot
        case .evening: min(eveningSlot, eveningMinutes - 60)
        case .any, nil: dayMinutes
        }
        guard let slot = at(slotMinutes) else { return nil }

        let fire = max(slot, checkIn.addingTimeInterval(afterCheckIn))
        if moment == .morning, let noon = at(morningLimit), fire > noon { return nil }
        guard fire <= limit else { return nil }
        return fire
    }

    /// Le parole: segue il momento, mai il testo dell'obiettivo. **Bozze**, per la psicologa.
    nonisolated static func body(for moment: GoalPhrases.Moment?) -> String {
        switch moment {
        case .morning: "Stamattina c'è una cosa piccola per te."
        case .daylight: "Oggi c'è una cosa piccola per te."
        case .evening: "Stasera c'è una cosa piccola per te."
        case .any, nil: "L'obiettivo di oggi è qui, quando ti va."
        }
    }

    /// Le prime risposte dell'app che non hanno promemoria anche se poi c'è un obiettivo: la
    /// giornata piena con «Dammi comunque un obiettivo», il fatto grave, il supporto, «Oggi c'è già».
    nonisolated static let quietOutcomes: Set<CheckInOutcome> = [.fullDay, .grave, .support, .commitment]

    /// Se questo obiettivo ha un promemoria: un obiettivo vero, non ancora fatto, in un giorno
    /// che non è fra quelli di `quietOutcomes`.
    static func applies(to goal: DailyGoal) -> Bool {
        guard !goal.isCompleted,
              goal.generationMode == .direct || goal.generationMode == .userWritten,
              !(goal.outcome.map(quietOutcomes.contains) ?? false),
              let text = goal.goalText, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        else { return false }
        return true
    }

    /// Il momento dell'obiettivo: solo per le frasi dell'app tenute così come sono (3c). Gli
    /// obiettivi scritti dalla persona, anche partendo da un esempio, non ce l'hanno.
    static func moment(of goal: DailyGoal) -> GoalPhrases.Moment? {
        guard goal.generationMode == .direct, let id = goal.templateID else { return nil }
        return GoalPhrases.shared.phrase(uuid: id)?.moment
    }

    /// L'obiettivo di oggi, se c'è.
    static func todayGoal(user: User, context: ModelContext) -> DailyGoal? {
        let today = AppClock.shared.today
        let userID = user.id
        return try? context.fetch(FetchDescriptor<DailyGoal>(
            predicate: #Predicate { $0.userID == userID && $0.date == today }
        )).first
    }
}
