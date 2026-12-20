import Foundation
import SwiftData
import Observation

/// Un pensiero del momento (issue #14): si apre dalla Home quando si vuole dire qualcosa di sé,
/// fuori dai check-in. Prima il colore (lo stesso cursore di sempre), poi, se si vuole, due
/// parole. Nessun limite al giorno.
///
/// Il colore si **somma** alla Home (vedi `HomeBackground`), ma non tocca il calendario: lì il
/// giorno resta del colore della sera, o del mattino. I pensieri si rileggono nella scheda
/// del giorno (5b).
@Observable
@MainActor
final class MomentViewModel {
    enum Step {
        case color
        case words
        /// Parole di rischio o di violenza: dopo «Salva», la pagina di supporto (Fase 10).
        case support
    }

    var step: Step = .color
    var moodValue: Double = 0.5
    var hasMovedMood = false
    var text = ""
    var usedDictation = false

    var mood: MoodColor? {
        hasMovedMood ? MoodScale.moodColor(for: moodValue) : nil
    }

    private var context: ModelContext?
    private var user: User?
    private var isSaved = false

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

    func continueToWords() {
        guard mood != nil else { return }
        step = .words
    }

    /// Salva il pensiero. Le parole sono facoltative: basta il colore. Passano dalla rete di
    /// sicurezza (Fase 10): con parole di rischio o di violenza, dopo il salvataggio c'è la pagina
    /// di supporto, e da lì si torna alla Home.
    func save() {
        guard !isSaved, let context, let user, let mood else { return }
        isSaved = true
        let words = text.trimmingCharacters(in: .whitespacesAndNewlines)
        context.insert(MoodEntry(
            userID: user.id,
            timestamp: AppClock.shared.now,
            type: .moment,
            color: mood,
            freeText: words.isEmpty ? nil : words,
            isDictated: usedDictation,
            valence: moodValue
        ))
        try? context.save()
        if SafetyCheck.needsSupport(words) { step = .support }
    }
}
