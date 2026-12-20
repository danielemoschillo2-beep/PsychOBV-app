import Foundation
import SwiftData
import Observation

/// Le 3 opzioni di 2a, verbatim dal design.
enum OnboardingMotivation: Int, CaseIterable {
    case change, moreCommitted, moreConsistent

    var title: String {
        switch self {
        case .change: "Ho bisogno di un cambiamento"
        case .moreCommitted: "Voglio darmi da fare di più"
        case .moreConsistent: "Voglio essere più costante"
        }
    }

    /// La risposta salvata nel profilo, che è il suo testo. Il testo di prima del 12 novembre
    /// 2026 («Voglio essere più impegnato/a», issue #40) resta valido: chi l'aveva scelto non
    /// deve ritrovarsi senza risposta.
    static func saved(_ text: String?) -> OnboardingMotivation? {
        if text == "Voglio essere più impegnato/a" { return .moreCommitted }
        return allCases.first { $0.title == text }
    }
}

/// Le 4 opzioni di 2b, con la barra di riempimento verbatim dal design (18/42/68/92%).
enum OnboardingFreeTime: Int, CaseIterable {
    case almostNone, someGaps, oneGoodHour, plentyOfTime

    var title: String {
        switch self {
        case .almostNone: "Poco tempo"
        case .someGaps: "Qualche minuto qua e là"
        case .oneGoodHour: "Circa un'ora"
        case .plentyOfTime: "Più di un'ora"
        }
    }

    var progress: CGFloat {
        switch self {
        case .almostNone: 0.18
        case .someGaps: 0.42
        case .oneGoodHour: 0.68
        case .plentyOfTime: 0.92
        }
    }
}

/// Le 4 opzioni di 2c. Copy diverso da quello del check-in serale (4b): qui è la fotografia
/// dello stato d'umore *di partenza*, non un check-in giornaliero. L'ordine dell'enum non
/// corrisponde all'ordine del design — la mappatura a `MoodColor` è esplicita in `moodColor`.
enum OnboardingMoodOption: Int, CaseIterable {
    case light, neutral, tense, heavy

    var title: String {
        switch self {
        case .light: "Leggero, va bene così"
        case .neutral: "Né su né giù"
        case .tense: "Teso, tutto insieme"
        case .heavy: "Pesante, poca voglia"
        }
    }

    var moodColor: MoodColor {
        switch self {
        case .light: .leggero
        case .neutral: .nonSaprei
        case .tense: .pieno
        case .heavy: .pesante
        }
    }
}

/// Lunedì...Domenica come nel design (2d), con conversione verso la convenzione
/// `Calendar` (domenica = 1 ... sabato = 7) usata da `User.pauseWeekday`.
enum Weekday: Int, CaseIterable {
    case monday, tuesday, wednesday, thursday, friday, saturday, sunday

    var title: String {
        switch self {
        case .monday: "Lunedì"
        case .tuesday: "Martedì"
        case .wednesday: "Mercoledì"
        case .thursday: "Giovedì"
        case .friday: "Venerdì"
        case .saturday: "Sabato"
        case .sunday: "Domenica"
        }
    }

    /// L'iniziale, come nella riga dei giorni del calendario.
    var initial: String { String(title.prefix(1)) }

    var calendarWeekday: Int {
        switch self {
        case .sunday: 1
        case .monday: 2
        case .tuesday: 3
        case .wednesday: 4
        case .thursday: 5
        case .friday: 6
        case .saturday: 7
        }
    }
}

@Observable
final class OnboardingViewModel {
    /// 8 passi: il nome (passo 6 di `piano-1.0.md`), poi 2a, 2b, 2c, 2d, gli orari, 2e, 2f.
    /// 2f viene saltato se `hasTrustedContact == false`.
    var step: Int = 0
    /// Prima dei passi, «Prima di cominciare»: l'app non sostituisce una terapia (5 ottobre 2026).
    /// Diventa vero quando la persona la tiene premuta; non conta fra i passi numerati.
    var hasReadNotice = false

    /// Come vuole essere chiamata. Facoltativo: «Preferisco di no» lo lascia vuoto.
    var name: String = ""

    var motivation: OnboardingMotivation?
    var freeTime: OnboardingFreeTime?
    /// L'umore iniziale si sceglie con lo **stesso cursore** del check-in del mattino (2c).
    /// Qui si tengono i valori grezzi; `mood` è la lettura in colore, che serve allo sfondo
    /// del passo dopo e al profilo.
    var moodValue: Double = 0.5
    var hasMovedMood = false

    /// Solo pesante ↔ bene: «Piena, troppo» non è più sul cursore (1 ottobre 2026), quindi
    /// `.tense` da qui non arriva più.
    var mood: OnboardingMoodOption? {
        guard hasMovedMood else { return nil }
        return switch MoodScale.moodColor(for: moodValue) {
        case .pesante: .heavy
        case .leggero: .light
        default: .neutral
        }
    }
    var pauseDay: Weekday?

    /// Gli orari dei promemoria di mattina e sera, in minuti dalla mezzanotte (2d bis, issue #22). Partono da
    /// quelli di sempre e si cambiano nel passo «Quando ti scrivo?». L'orario della sera decide
    /// anche quando l'onboarding è «troppo tardi» per cominciare oggi (vedi `FirstDay`).
    var morningMinutes: Int = 7 * 60 + 30
    var eveningMinutes: Int = 21 * 60 + 30
    /// Il promemoria dell'obiettivo durante il giorno (issue #37): acceso di partenza.
    var dayMinutes: Int = GoalReminder.defaultMinutes
    var dayReminderOn = true

    var hasTrustedContact = true
    var trustedContactName: String = ""
    var trustedContactRelation: String = ""
    /// Scelto dai contatti, facoltativo.
    var trustedContactPhone: String = ""
    var presetMessage: String = ""

    var isComplete = false

    /// Vero mentre si torna al passo prima: il passo rientra da sinistra invece che da destra.
    var isGoingBack = false

    /// Il messaggio scritto dall'app per l'ultimo nome. Tornando indietro e cambiando il nome,
    /// il messaggio si riscrive solo se la persona non l'aveva toccato.
    private var suggestedMessage: String?

    /// Passi effettivamente mostrati, esclude 2f se non c'è una persona di fiducia.
    /// 0 nome · 1 motivazione · 2 tempo libero · 3 umore · 4 giorno libero · 5 orari · 6 persona · 7 messaggio.
    var totalSteps: Int { hasTrustedContact ? 8 : 7 }

    var canAdvance: Bool {
        switch step {
        case 0: true // il nome si può non dare
        case 1: motivation != nil
        case 2: freeTime != nil
        case 3: mood != nil
        case 4: pauseDay != nil
        case 5: true // gli orari partono già scelti
        case 6: true // la persona di fiducia è sempre saltabile
        case 7: true
        default: false
        }
    }

    /// Dal secondo passo in poi si torna al passo prima (issue #36). Le risposte restano.
    var canGoBack: Bool { step > 0 }

    func goBack() {
        guard canGoBack else { return }
        isGoingBack = true
        step -= 1
    }

    func advance() {
        isGoingBack = false
        if step == 6 && !hasTrustedContact {
            // Salta 2f: senza contatto non c'è nessuno a cui scrivere il messaggio predefinito.
            step = 7
            complete()
            return
        }
        if step >= 7 {
            complete()
            return
        }
        if step == 6, presetMessage.isEmpty || presetMessage == suggestedMessage {
            presetMessage = PresetMessage.suggested(to: trustedContactName, from: name)
            suggestedMessage = presetMessage
        }
        step += 1
    }

    /// «Preferisco di no» sul nome: si va avanti senza, anche se qualcosa era scritto (la vista
    /// chiede prima di buttarlo via).
    func skipName() {
        name = ""
        advance()
    }

    func skipTrustedContact() {
        hasTrustedContact = false
        trustedContactName = ""
        trustedContactRelation = ""
        trustedContactPhone = ""
        complete()
    }

    private func complete() {
        isComplete = true
    }

    /// Applica lo stato raccolto in un nuovo `User` e lo salva. Da chiamare una sola volta,
    /// quando `isComplete` diventa true.
    @MainActor
    func save(context: ModelContext) {
        let user = User(creationDate: AppClock.shared.now, authMethod: .local)
        user.name = name
        user.motivation = motivation?.title
        user.freeTimeLevel = freeTime?.rawValue
        user.initialMood = mood?.moodColor
        user.initialMoodValue = hasMovedMood ? moodValue : nil
        user.pauseWeekday = pauseDay?.calendarWeekday
        user.reminderMorningHour = morningMinutes / 60
        user.reminderMorningMinute = morningMinutes % 60
        user.reminderEveningHour = eveningMinutes / 60
        user.reminderEveningMinute = eveningMinutes % 60
        user.reminderDayEnabled = dayReminderOn
        user.reminderDayHour = dayMinutes / 60
        user.reminderDayMinute = dayMinutes % 60

        if hasTrustedContact, !trustedContactName.trimmingCharacters(in: .whitespaces).isEmpty {
            user.trustedContactName = trustedContactName
            user.trustedContactRelation = trustedContactRelation.isEmpty ? nil : trustedContactRelation
            user.trustedContactPhone = trustedContactPhone.isEmpty ? nil : trustedContactPhone
            user.presetMessage = presetMessage.isEmpty ? nil : presetMessage
        }

        context.insert(user)
        try? context.save()
    }
}
