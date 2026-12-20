import SwiftUI

/// In cima a ogni passo dell'onboarding: la freccia «←» per tornare al passo prima e, sotto,
/// la barra di avanzamento (issue #36, scelte di Daniele a pop-up, 13 ottobre 2026).
///
/// Nel primo passo la freccia non c'è (non si torna all'avviso «Prima di cominciare», che si
/// rilegge nelle impostazioni), ma il suo posto resta: così il titolo non salta da un passo
/// all'altro.
struct OnboardingHeader: View {
    let step: Int
    let total: Int
    var onBack: (() -> Void)? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button {
                Haptics.soft()
                onBack?()
            } label: {
                Text("←")
                    .font(.app(26, weight: .light))
                    .foregroundStyle(AppColors.softText(0.45))
                    .frame(width: 44, height: 34, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Indietro")
            .opacity(onBack == nil ? 0 : 1)
            .disabled(onBack == nil)
            .accessibilityHidden(onBack == nil)

            OnboardingProgressBar(step: step, total: total)
                .allowsHitTesting(false)
        }
    }
}
