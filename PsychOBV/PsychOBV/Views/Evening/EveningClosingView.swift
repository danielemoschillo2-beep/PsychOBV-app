import SwiftUI

/// 4c — la chiusura. Nessun riepilogo, nessun punteggio: «Buonanotte.» e basta, col nome se la
/// persona l'ha dato (passo 6).
struct EveningClosingView: View {
    var name: String? = nil
    let onClose: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 16) {
                Text(name.map { "Buonanotte, \($0)." } ?? "Buonanotte.")
                    .font(.app(36, weight: .medium, relativeTo: .largeTitle))
                    .fixedSize(horizontal: false, vertical: true)
                    .tracking(-1.4)
                    .foregroundStyle(AppColors.ink)

                Text("Ci vediamo domani.")
                    .font(.app(20, relativeTo: .title3))
                    .foregroundStyle(AppColors.secondaryText(0.6))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .riseIn()

            PrimaryButton(title: "Chiudi") {
                Haptics.soft()
                onClose()
            }
        }
        .padding(.horizontal, AppSpacing.screenHorizontal)
        .padding(.top, 16)
        .padding(.bottom, 44)
    }
}
