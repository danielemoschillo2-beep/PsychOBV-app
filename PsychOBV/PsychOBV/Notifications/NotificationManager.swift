import Foundation
import UserNotifications
import SwiftData
import os

/// Notifiche locali, non push (specifica sezione 7).
///
/// **Regola del design**: al massimo tre al giorno, mattina, sera e, nei giorni con un obiettivo,
/// un promemoria durante il giorno (issue #37, ottobre 2026; prima erano due). Nessuna insiste:
/// se non si risponde, non torna. Una notifica che rimprovera è il modo più rapido
/// per far disinstallare l'app.
@MainActor
enum NotificationManager {
    // `nonisolated`: il logger si usa anche nella risposta di UNUserNotificationCenter,
    // che arriva fuori dal main actor.
    nonisolated private static let logger = Logger(subsystem: "com.danielemoschillo.PsychOBV", category: "notifications")

    /// Prefisso delle notifiche del mattino: una per giorno, `psychobv.morning.2026-09-15`.
    static let morningID = "psychobv.morning"
    static let eveningID = "psychobv.evening"
    static let goalID = "psychobv.goal"

    private static let morningTitle = "Buongiorno"
    /// Solo per l'anteprima di debug: la notifica vera usa la domanda del giorno.
    private static let morningBody = "Cosa hai in testa stamattina?"

    /// Quanti giorni di notifiche del mattino tenere programmati. Si riprogrammano a ogni
    /// apertura dell'app; se l'app non si apre per due settimane, smettono. È coerente con
    /// la regola «nessuna notifica insiste».
    static let morningDaysAhead = 14

    /// Mattina e sera, con gli orari scelti. La sera di oggi si salta se la riflessione è già
    /// fatta o lasciata stare. La chiamano l'apertura dell'app e le impostazioni (8b).
    static func reschedule(for user: User, context: ModelContext) {
        scheduleMorning(hour: user.reminderMorningHour, minute: user.reminderMorningMinute)
        let today = AppClock.shared.today
        scheduleEvening(
            hour: user.reminderEveningHour,
            minute: user.reminderEveningMinute,
            skippingToday: EveningSchedule.isDone(today: today, user: user, context: context)
                || EveningSchedule.wasSkipped(today: today)
                // La sera dell'onboarding fatto tardi l'umore è appena stato chiesto (#21).
                || FirstDay.isLateStart(user: user, today: today)
        )
        refreshGoalReminder(for: user, context: context)
    }

    /// Il promemoria dell'obiettivo di oggi (issue #37): lo toglie e, se serve ancora, lo rimette
    /// all'ora che dice `GoalReminder`. Lo chiamano la scelta dell'obiettivo, «Fatto», l'apertura
    /// dell'app e le impostazioni. Ricalcolato dopo che è arrivato, cade nel passato: non torna.
    static func refreshGoalReminder(for user: User, context: ModelContext) {
        let center = UNUserNotificationCenter.current()
        let today = AppClock.shared.today
        // Anche quello di ieri: all'una di notte «oggi» è ancora ieri.
        let ids = (-1...1).compactMap { Calendar.current.date(byAdding: .day, value: $0, to: today) }.map(goalRequestID)
        center.removePendingNotificationRequests(withIdentifiers: ids)

        guard user.reminderDayEnabled,
              let goal = GoalReminder.todayGoal(user: user, context: context),
              GoalReminder.applies(to: goal),
              let checkIn = goal.checkInTime else { return }
        let moment = GoalReminder.moment(of: goal)
        guard let fire = GoalReminder.fireDate(
            moment: moment,
            checkIn: checkIn,
            dayMinutes: user.reminderDayHour * 60 + user.reminderDayMinute,
            eveningMinutes: user.reminderEveningHour * 60 + user.reminderEveningMinute
        ) else { return }
        // La regola ragiona con l'orologio dell'app (spostabile dal pannello di test); il sistema
        // consegna con l'ora vera del telefono.
        let realFire = fire.addingTimeInterval(-AppClock.shared.offset)
        guard realFire > .now else { return }

        let content = UNMutableNotificationContent()
        content.body = GoalReminder.body(for: moment)
        content.sound = .default
        let components = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: realFire)
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
        add(UNNotificationRequest(identifier: goalRequestID(today), content: content, trigger: trigger))
    }

    private static func goalRequestID(_ day: Date) -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: day)
        return String(format: "%@.%04d-%02d-%02d", goalID, c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    static func requestPermissionIfNeeded() async {
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        guard settings.authorizationStatus == .notDetermined else { return }
        _ = try? await center.requestAuthorization(options: [.alert, .sound])
    }

    /// Programma le notifiche del mattino dei prossimi `morningDaysAhead` giorni, ognuna con
    /// **la domanda di quel giorno**: la notifica e la schermata 3a devono dire la stessa cosa.
    /// Per questo non basta un'unica notifica ripetuta con un testo fisso.
    ///
    /// Usa l'orologio vero: il sistema consegna le notifiche secondo l'ora del telefono.
    static func scheduleMorning(hour: Int, minute: Int) {
        let center = UNUserNotificationCenter.current()
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)

        // Toglie quelle di ieri..fra 14 giorni e la vecchia notifica unica ripetuta.
        let ids = (-1...morningDaysAhead).compactMap { offset in
            calendar.date(byAdding: .day, value: offset, to: today).map(morningRequestID)
        }
        center.removePendingNotificationRequests(withIdentifiers: ids + [morningID])

        for offset in 0..<morningDaysAhead {
            guard let day = calendar.date(byAdding: .day, value: offset, to: today),
                  let fireDate = calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day),
                  fireDate > .now else { continue }

            let content = UNMutableNotificationContent()
            content.title = morningTitle
            content.body = MorningQuestion.forDay(day, calendar: calendar).text
            content.sound = .default

            let components = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: fireDate)
            let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
            add(UNNotificationRequest(identifier: morningRequestID(day), content: content, trigger: trigger))
        }
    }

    private static func morningRequestID(_ day: Date) -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: day)
        return String(format: "%@.%04d-%02d-%02d", morningID, c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    /// Promemoria della sera per i prossimi `morningDaysAhead` giorni, uno per giorno (non una
    /// notifica unica ripetuta): così, se la riflessione è già fatta o lasciata stare, quella di
    /// stasera si toglie (`cancelEvening`) e le altre sere restano.
    static func scheduleEvening(hour: Int, minute: Int, skippingToday: Bool = false) {
        let center = UNUserNotificationCenter.current()
        let calendar = Calendar.current
        // Il giorno dell'app (#33): all'una di notte «stasera» è ancora quella di ieri, e saltarla
        // non deve togliere il promemoria di domani sera.
        let today = AppClock.day(of: .now, calendar: calendar)

        let ids = (-1...morningDaysAhead).compactMap { offset in
            calendar.date(byAdding: .day, value: offset, to: today).map(eveningRequestID)
        }
        center.removePendingNotificationRequests(withIdentifiers: ids + [eveningID])

        for offset in (skippingToday ? 1 : 0)..<morningDaysAhead {
            guard let day = calendar.date(byAdding: .day, value: offset, to: today),
                  let fireDate = calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day),
                  fireDate > .now else { continue }

            let content = UNMutableNotificationContent()
            content.title = "Buonasera"
            content.body = "Com'è andata oggi?"
            content.sound = .default

            let components = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: fireDate)
            let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
            add(UNNotificationRequest(identifier: eveningRequestID(day), content: content, trigger: trigger))
        }
    }

    /// Toglie il promemoria di una sera sola (riflessione già fatta o lasciata stare).
    static func cancelEvening(on day: Date) {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [eveningRequestID(day)])
    }

    private static func eveningRequestID(_ day: Date) -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: day)
        return String(format: "%@.%04d-%02d-%02d", eveningID, c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    static func cancelAll() async {
        let center = UNUserNotificationCenter.current()
        let ids = await center.pendingNotificationRequests()
            .map(\.identifier)
            .filter { $0.hasPrefix("psychobv.") }
        center.removePendingNotificationRequests(withIdentifiers: ids)
    }

    private static func add(_ request: UNNotificationRequest) {
        let id = request.identifier
        UNUserNotificationCenter.current().add(request) { error in
            if let error {
                logger.error("Notifica \(id, privacy: .public) non programmata: \(error.localizedDescription, privacy: .public)")
            }
        }
    }
}

#if DEBUG
/// Strumenti per provare le notifiche senza aspettare le 7:30. Usano l'orologio **vero**:
/// il sistema consegna le notifiche secondo l'ora del telefono, non quella spostata dell'app.
extension NotificationManager {
    struct PendingInfo: Identifiable {
        let id: String
        let title: String
        let body: String
        let nextFire: Date?
        let repeats: Bool
    }

    static func authorizationDescription() async -> String {
        switch await UNUserNotificationCenter.current().notificationSettings().authorizationStatus {
        case .authorized: "concesso"
        case .denied: "negato"
        case .notDetermined: "non ancora chiesto"
        case .provisional: "provvisorio"
        case .ephemeral: "temporaneo"
        @unknown default: "sconosciuto"
        }
    }

    static func pending() async -> [PendingInfo] {
        await UNUserNotificationCenter.current().pendingNotificationRequests().map { request in
            let calendarTrigger = request.trigger as? UNCalendarNotificationTrigger
            let intervalTrigger = request.trigger as? UNTimeIntervalNotificationTrigger
            return PendingInfo(
                id: request.identifier,
                title: request.content.title,
                body: request.content.body,
                nextFire: calendarTrigger?.nextTriggerDate() ?? intervalTrigger?.nextTriggerDate(),
                repeats: request.trigger?.repeats ?? false
            )
        }
        .sorted { ($0.nextFire ?? .distantFuture) < ($1.nextFire ?? .distantFuture) }
    }

    /// Prova il **percorso vero**: riprogramma la notifica del mattino (stesso codice,
    /// stesso trigger giornaliero) al prossimo minuto utile dell'orologio del telefono.
    /// Resta così finché non si ripristina o si riapre l'app, che rimette l'orario scelto.
    /// - Returns: l'orario programmato.
    @discardableResult
    static func scheduleRealMorningSoon() -> Date {
        let now = Date.now
        // Almeno 20 secondi di margine: il tempo di uscire dall'app.
        let target = Calendar.current.date(byAdding: .second, value: 80, to: now) ?? now
        let components = Calendar.current.dateComponents([.hour, .minute], from: target)
        scheduleMorning(hour: components.hour ?? 0, minute: components.minute ?? 0)
        return Calendar.current.date(bySettingHour: components.hour ?? 0, minute: components.minute ?? 0, second: 0, of: target) ?? target
    }

    /// Anteprima veloce del contenuto della mattina, fra `seconds` secondi. Identificativo
    /// separato: non tocca la notifica vera.
    static func scheduleMorningPreview(inSeconds seconds: TimeInterval) {
        let content = UNMutableNotificationContent()
        content.title = morningTitle
        content.body = morningBody
        content.sound = .default
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, seconds), repeats: false)
        UNUserNotificationCenter.current().add(
            UNNotificationRequest(identifier: "psychobv.debug.preview", content: content, trigger: trigger)
        )
    }
}
#endif
