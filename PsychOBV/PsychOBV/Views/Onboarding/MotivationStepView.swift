import SwiftUI

/// 2a — Motivazione.
struct MotivationStepView: View {
    @Bindable var viewModel: OnboardingViewModel

    var body: some View {
        OnboardingStepScaffold(
            step: 1,
            total: viewModel.totalSteps,
            title: "Cosa ti porta qui?",
            subtitle: "Non c'è una risposta giusta. Serve solo a capire da dove partiamo.",
            content: {
                VStack(spacing: 12) {
                    ForEach(OnboardingMotivation.allCases, id: \.self) { option in
                        OptionCard(
                            title: option.title,
                            isSelected: viewModel.motivation == option,
                            action: { viewModel.motivation = option }
                        )
                    }
                }
            },
            primaryTitle: "Avanti",
            primaryEnabled: viewModel.canAdvance,
            primaryAction: viewModel.advance,
            onBack: viewModel.goBack
        )
    }
}
