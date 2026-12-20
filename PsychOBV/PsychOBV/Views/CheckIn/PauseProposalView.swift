import SwiftUI

/// La pausa proposta (Fase 9, passo 7): al terzo giorno faticoso di fila l'app propone di
/// prendersi il giorno, anche se non è il giorno libero. Solo proposta, mai imposta, al massimo
/// una volta a settimana. Se la prende, la serie non si muove; se no, il check-in va avanti
/// (algoritmo.md, sezioni 1 e 6).
///
/// Stesso impianto della 10d. Il tasto pieno è quello che propone (deciso da Daniele,
/// 29 settembre 2026). Copy **di test**.
struct PauseProposalView: View {
    var mood: MoodColor? = nil
    var valence: Double? = nil
    let onAccept: () -> Void
    let onDecline: () -> Void

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        ZStack {
            AppColors.backgroundAlt.ignoresSafeArea()

            CheckInBackground(mood: mood, valence: valence, dark: colorScheme == .dark)

            VStack(alignment: .leading, spacing: 0) {
                Text("STAMATTINA")
                    .font(.app(11.5, weight: .medium))
                    .tracking(1.05)
                    .foregroundStyle(AppColors.smallText(0.42))

                VStack(alignment: .leading, spacing: 22) {
                    Text("Sono giorni pesanti.")
                        .font(.app(37, weight: .medium, relativeTo: .title))
                        .fixedSize(horizontal: false, vertical: true)
                        .tracking(-1.5)
                        .foregroundStyle(AppColors.ink)

                    Text("Vuoi prenderti una pausa, oggi? Niente da fare, e i tuoi giorni di fila restano come sono.")
                        .font(.app(20, relativeTo: .body))
                        .foregroundStyle(AppColors.secondaryText(0.58))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)

                VStack(spacing: 11) {
                    PrimaryButton(title: "Sì, oggi mi fermo") {
                        Haptics.soft()
                        onAccept()
                    }
                    SecondaryTextButton(title: "No, vado avanti", action: onDecline)
                }
            }
            .padding(.top, 74)
            .padding(.horizontal, AppSpacing.screenHorizontal)
            .padding(.bottom, 44)
        }
    }
}
