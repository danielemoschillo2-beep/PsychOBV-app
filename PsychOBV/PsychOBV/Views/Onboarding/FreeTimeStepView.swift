import SwiftUI

/// 2b — Tempo libero.
struct FreeTimeStepView: View {
    @Bindable var viewModel: OnboardingViewModel

    var body: some View {
        OnboardingStepScaffold(
            step: 2,
            total: viewModel.totalSteps,
            title: "Quanto tempo vuoi dare al tuo obiettivo, in una giornata normale?",
            subtitle: "Così ti propongo cose che ci stanno.",
            content: {
                VStack(spacing: 11) {
                    ForEach(OnboardingFreeTime.allCases, id: \.self) { option in
                        OptionCard(
                            title: option.title,
                            subtitleProgress: option.progress,
                            isSelected: viewModel.freeTime == option,
                            action: { viewModel.freeTime = option }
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
