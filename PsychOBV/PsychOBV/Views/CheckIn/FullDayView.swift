import SwiftUI

/// 10c — l'algoritmo asseconda la giornata piena e **rinuncia a dare un obiettivo**.
/// Questo comportamento distingue l'app da una lista di cose da fare e va tenuto
/// anche se abbassa il numero di obiettivi completati.
struct FullDayView: View {
    /// L'umore scelto sul cursore: anche qui il colore prosegue.
    var mood: MoodColor? = nil
    var valence: Double? = nil
    let onAccept: () -> Void
    let onRequestAnyway: () -> Void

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
                    Text("Oggi non ti chiedo niente.")
                        .font(.app(37, weight: .medium, relativeTo: .title))
                        .fixedSize(horizontal: false, vertical: true)
                        .tracking(-1.5)
                        .foregroundStyle(AppColors.ink)

                    Text("Hai scritto che la giornata è già piena. Aggiungere una cosa da fare non ti aiuta.")
                        .font(.app(20, relativeTo: .body))
                        .foregroundStyle(AppColors.secondaryText(0.58))

                    Text("Se stasera avanza un momento, metti via il telefono e fai cinque respiri lenti prima di dormire. È solo un'idea, non una cosa da fare.")
                        .font(.app(19, relativeTo: .body))
                        .foregroundStyle(AppColors.secondaryText(0.72))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, 20)
                        .padding(.horizontal, 22)
                        .background(
                            RoundedRectangle(cornerRadius: AppSpacing.cardRadius)
                                .fill(AppColors.surface(0.78))
                        )
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)

                VStack(spacing: 11) {
                    PrimaryButton(title: "Va bene", action: onAccept)

                    Button(action: onRequestAnyway) {
                        Text("Dammi comunque un obiettivo")
                            .font(.app(16))
                            .foregroundStyle(AppColors.smallText(0.45))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 16)
                            .padding(.horizontal, 22)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.top, 74)
            .padding(.horizontal, AppSpacing.screenHorizontal)
            .padding(.bottom, 44)
        }
    }
}
