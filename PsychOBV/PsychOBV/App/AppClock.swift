import Foundation
import Observation

/// L'ora percepita dall'app. **Tutto il codice che ragiona su "oggi" deve chiederla qui**,
/// mai a `Date.now`: è l'unico modo per provare serie, giorni saltati e giorni di pausa
/// senza aspettare giorni veri.
///
/// **Il giorno dell'app comincia alle 4 di mattina, non a mezzanotte** (issue #33). Fra
/// mezzanotte e le 4 è ancora ieri: la Home di ieri, la sera di ieri, «Fatto» per l'obiettivo
/// di ieri. Chi apre l'app a mezzanotte e mezza non si sente chiedere com'è partita la
/// giornata. Per questo un istante non si assegna mai a un giorno con `startOfDay`, ma con
/// `AppClock.day(of:)`, e un giorno va da `start(of:)` a `end(of:)`.
///
/// Nella versione consegnata lo scarto è sempre zero e non esiste modo di cambiarlo:
/// i metodi che lo spostano sono compilati solo in `DEBUG`.
@Observable
final class AppClock {
    static let shared = AppClock()

    /// L'ora in cui comincia il giorno dell'app.
    nonisolated static let dayStartHour = 4

    /// Secondi da aggiungere all'ora vera.
    private(set) var offset: TimeInterval = 0

    var now: Date { Date.now.addingTimeInterval(offset) }

    /// Il giorno dell'app adesso (mezzanotte della sua data): fino alle 4 è quello di ieri.
    var today: Date { Self.day(of: now) }

    private init() {
        #if DEBUG
        offset = UserDefaults.standard.double(forKey: Self.offsetKey)
        #endif
    }

    // MARK: - Il giorno dell'app

    /// Il giorno dell'app a cui appartiene un istante, come mezzanotte della sua data: una
    /// riflessione salvata all'una di notte appartiene alla sera prima. Guarda l'ora sul
    /// quadrante e non sottrae quattro ore di secondi, così regge anche il cambio dell'ora legale.
    nonisolated static func day(of date: Date, calendar: Calendar = .current) -> Date {
        let midnight = calendar.startOfDay(for: date)
        guard calendar.component(.hour, from: date) < dayStartHour else { return midnight }
        return calendar.date(byAdding: .day, value: -1, to: midnight) ?? midnight
    }

    /// Quando comincia il giorno dell'app `day`: le 4 di quella data.
    nonisolated static func start(of day: Date, calendar: Calendar = .current) -> Date {
        let midnight = calendar.startOfDay(for: day)
        return calendar.date(bySettingHour: dayStartHour, minute: 0, second: 0, of: midnight) ?? midnight
    }

    /// Quando finisce il giorno dell'app `day`: le 4 del giorno dopo.
    nonisolated static func end(of day: Date, calendar: Calendar = .current) -> Date {
        let midnight = calendar.startOfDay(for: day)
        let next = calendar.date(byAdding: .day, value: 1, to: midnight) ?? midnight
        return start(of: next, calendar: calendar)
    }

    /// `true` se l'istante `date` appartiene al giorno dell'app `day`.
    nonisolated static func isDate(_ date: Date, inDay day: Date, calendar: Calendar = .current) -> Bool {
        calendar.isDate(Self.day(of: date, calendar: calendar), inSameDayAs: day)
    }

    #if DEBUG
    private static let offsetKey = "debug.clockOffset"

    var isShifted: Bool { abs(offset) > 1 }

    func setOffset(_ newValue: TimeInterval) {
        offset = newValue
        UserDefaults.standard.set(newValue, forKey: Self.offsetKey)
    }

    func shift(days: Int) {
        let shifted = Calendar.current.date(byAdding: .day, value: days, to: now) ?? now
        setOffset(shifted.timeIntervalSince(Date.now))
    }

    /// Porta l'ora percepita a hh:mm dello stesso giorno dell'app. Prima delle 4 è la notte
    /// che lo chiude: `-debugTime 01:30` è l'una e mezza dopo la sera di oggi, non quella prima.
    func setTime(hour: Int, minute: Int) {
        let calendar = Calendar.current
        var base = today
        if hour < Self.dayStartHour {
            base = calendar.date(byAdding: .day, value: 1, to: base) ?? base
        }
        guard let target = calendar.date(bySettingHour: hour, minute: minute, second: 0, of: base) else { return }
        setOffset(target.timeIntervalSince(Date.now))
    }

    func reset() { setOffset(0) }
    #endif
}
