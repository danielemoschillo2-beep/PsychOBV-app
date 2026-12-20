import SwiftUI

/// Barra di avanzamento in alto durante l'onboarding. Solo la linea che avanza, senza «2 di 6»
/// (tolto a settembre 2026): per chi usa VoiceOver il passo resta detto a voce.
struct OnboardingProgressBar: View {
    let step: Int       // 0-based
    let total: Int

    var body: some View {
        ProgressLine(progress: fraction(step + 1), from: fraction(step))
            .accessibilityElement()
            .accessibilityLabel("Passo \(step + 1) di \(total)")
    }

    private func fraction(_ done: Int) -> CGFloat {
        guard total > 0 else { return 0 }
        return CGFloat(done) / CGFloat(total)
    }
}
