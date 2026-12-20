import SwiftUI

/// 2c — l'umore di partenza. Da settembre 2026 si sceglie con **lo stesso cursore** del
/// check-in del mattino (3b): una cosa sola da imparare, uguale ovunque nell'app.
/// Solo pesante ↔ bene: «Piena, troppo» non è più sul cursore (1 ottobre 2026).
struct InitialMoodStepView: View {
    @Bindable var viewModel: OnboardingViewModel

    var body: some View {
        MoodSliderView(
            header: .onboarding(step: 3, total: viewModel.totalSteps),
            title: "Come stai adesso?",
            subtitle: "Scorri col dito a destra o a sinistra, dove vuoi sullo schermo. Il colore cambia con te.",
            value: $viewModel.moodValue,
            hasMoved: $viewModel.hasMovedMood,
            primaryTitle: "Avanti",
            // Nell'onboarding non c'è «Salta»: è la domanda che dà il colore a tutto il resto.
            secondaryTitle: nil,
            onContinue: viewModel.advance,
            onBack: viewModel.goBack
        )
    }
}
