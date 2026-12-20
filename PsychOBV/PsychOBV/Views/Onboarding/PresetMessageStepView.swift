import SwiftUI

/// 2f — Messaggio predefinito. Precompilato, modificabile. Verrà usato da "Parliamone" (Fase 6/7).
struct PresetMessageStepView: View {
    @Bindable var viewModel: OnboardingViewModel
    @FocusState private var isFocused: Bool

    var body: some View {
        OnboardingStepScaffold(
            step: 7,
            total: viewModel.totalSteps,
            title: "Cosa le scriviamo?",
            subtitle: "Il messaggio è già pronto, così non devi trovare le parole in un brutto momento.",
            content: {
                VStack(alignment: .leading, spacing: 14) {
                    TextEditor(text: $viewModel.presetMessage)
                        .font(.app(21, relativeTo: .title3))
                        .foregroundStyle(AppColors.ink)
                        .scrollContentBackground(.hidden)
                        .frame(minHeight: 100)
                        .padding(18)
                        .background(AppColors.ink.opacity(0.03))
                        .clipShape(RoundedRectangle(cornerRadius: AppSpacing.cardRadius))
                        .focused($isFocused)

                    Text("Lo vedrai prima di mandarlo, ogni volta. Puoi cambiarlo adesso o quando serve.")
                        .font(.app(15, relativeTo: .footnote))
                        .foregroundStyle(AppColors.smallText(0.45))
                        .padding(.horizontal, 2)
                }
            },
            primaryTitle: "Avanti",
            primaryEnabled: true,
            primaryAction: viewModel.advance,
            onBack: viewModel.goBack
        )
    }
}
