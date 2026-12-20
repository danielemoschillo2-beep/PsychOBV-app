import Foundation
import SwiftData
import Observation

enum EveningCheckInStep {
    case color      // 4b
    case words      // 4a
    case closing    // 4c
    /// Parole di rischio o di violenza: la pagina di supporto, al posto di «Buonanotte» (Fase 10).
    case support
}

/// La riflessione della sera: prima il colore, poi le parole, poi «Buonanotte».
///
/// Regola non negoziabile (design, sezione 4): **l'obiettivo del mattino non compare mai**,
/// né come domanda né come promemoria. La sera è un momento a sé.
@Observable
@MainActor
final class EveningCheckInViewModel {
    var step: EveningCheckInStep = .color
    /// Il cursore della sera: lo stesso del mattino (3b).
    var moodValue: Double = 0.5
    var hasMovedMood = false
    /// «Piena, troppo»: non si sceglie più col cursore (1 ottobre 2026). Resta solo per un
    /// profilo fatto prima, con «Piena» nell'onboarding, che comincia già la sera stessa (#21).
    private(set) var isTense = false
    var text = ""
    /// Le parole vengono (anche) dal microfono.
    var usedDictation = false

    /// Il colore della sera, `nil` finché non si è detto niente.
    var mood: MoodColor? {
        if isTense { return .pieno }
        return hasMovedMood ? MoodScale.moodColor(for: moodValue) : nil
    }

    private var context: ModelContext?
    private var user: User?
    /// Come vuole essere chiamata, per il saluto (passo 6). `nil` se non l'ha detto.
    var userName: String? { user?.name }
    private var isSaved = false

    var canContinue: Bool { mood != nil }

    /// La posizione del cursore da salvare. `nil` con «Piena, troppo», che non sta sulla linea.
    private var valence: Double? {
        isTense ? nil : (hasMovedMood ? moodValue : nil)
    }

    var canFinish: Bool {
        !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    func start(context: ModelContext, user: User) {
        self.context = context
        self.user = user
        // Il dizionario della rete di sicurezza, in sottofondo mentre la persona scrive.
        StoryReader.warmUp()
        #if DEBUG
        // `-debugWords "parole"`: le parole già scritte, per provare le schermate senza tastiera.
        if text.isEmpty, let words = UserDefaults.standard.string(forKey: "debugWords") { text = words }
        #endif
    }

    /// La sera dell'onboarding fatto tardi, con «Comincio già stasera» (issue #21): l'umore è
    /// appena stato chiesto nell'onboarding, quindi niente cursore. Si va dritti alle parole,
    /// con quel colore (stesso principio della #11 per il mattino).
    func startFromOnboardingMood(of user: User) {
        guard let initial = user.initialMood else { return }
        if initial == .pieno {
            isTense = true
        } else {
            moodValue = user.initialMoodValue ?? MoodScale.typicalValue(for: initial) ?? 0.5
            hasMovedMood = true
        }
        step = .words
    }

    /// 4b → 4a.
    func continueToWords() {
        guard mood != nil else { return }
        step = .words
    }

    /// «Ho finito» in 4a. Le parole passano dalla rete di sicurezza (Fase 10): con parole di
    /// rischio o di violenza, al posto di «Buonanotte» la pagina di supporto (deciso da Daniele,
    /// 30 settembre 2026). Si salvano comunque, come sempre.
    func finish() {
        let words = text.trimmingCharacters(in: .whitespacesAndNewlines)
        save(text: words)
        step = SafetyCheck.needsSupport(words) ? .support : .closing
    }

    /// «Stasera lascio stare» in 4a: il colore è stato scelto e resta, le parole no.
    /// Nessuna conseguenza sulla serie.
    func leaveWords() {
        save(text: nil)
        step = .closing
    }

    /// «Stasera lascio stare» in 4b, prima di scegliere un colore: non si salva niente,
    /// si ricorda solo di non riproporla stasera.
    func skipTonight() {
        EveningSchedule.markSkipped(today: AppClock.shared.today)
        NotificationManager.cancelEvening(on: AppClock.shared.today)
    }

    private func save(text: String?) {
        guard !isSaved, let context, let user, let mood else { return }
        isSaved = true
        context.insert(MoodEntry(
            userID: user.id,
            timestamp: AppClock.shared.now,
            type: .eveningReflection,
            color: mood,
            freeText: (text?.isEmpty ?? true) ? nil : text,
            isDictated: usedDictation && !(text?.isEmpty ?? true),
            valence: valence
        ))
        try? context.save()
        // Fatta prima del promemoria: stasera il promemoria non serve più.
        NotificationManager.cancelEvening(on: AppClock.shared.today)
    }
}

extension MoodColor {
    /// Le parole di 4b, nell'ordine del design.
    var eveningTitle: String {
        switch self {
        case .leggero: "Leggera"
        case .pesante: "Pesante"
        case .pieno: "Piena, troppo"
        case .nonSaprei: "Non saprei dire"
        }
    }
}
