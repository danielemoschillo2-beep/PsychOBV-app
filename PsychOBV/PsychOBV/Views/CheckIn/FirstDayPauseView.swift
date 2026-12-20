import SwiftUI

/// Il primo giorno vero cade nel giorno libero (issue #16). Prima di dare la pausa si chiede:
/// cominciare subito, con una cosa piccola, spesso è il modo più semplice per partire.
/// Si può comunque tenere il giorno libero, senza conseguenze. Succede una volta sola.
///
/// Stesso impianto di 10d. Copy **di test**.
struct FirstDayPauseView: View {
    let weekdayName: String
    var mood: MoodColor? = nil
    var valence: Double? = nil
    let onStart: () -> Void
    let onKeepFree: () -> Void

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        ZStack {
            AppColors.backgroundAlt.ignoresSafeArea()

            CheckInBackground(mood: mood, valence: valence, dark: colorScheme == .dark)

            VStack(alignment: .leading, spacing: 0) {
                Text(weekdayName.uppercased())
                    .font(.app(11.5, weight: .medium))
                    .tracking(1.05)
                    .foregroundStyle(AppColors.smallText(0.42))

                VStack(alignment: .leading, spacing: 22) {
                    Text("Oggi sarebbe il tuo giorno libero.")
                        .font(.app(37, weight: .medium, relativeTo: .title))
                        .tracking(-1.5)
                        .foregroundStyle(AppColors.ink)
                        .fixedSize(horizontal: false, vertical: true)

                    Text("Ma è anche il tuo primo giorno. Cominciare subito, con una cosa piccola, spesso è il modo più semplice per partire.")
                        .font(.app(20, relativeTo: .body))
                        .foregroundStyle(AppColors.secondaryText(0.58))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)

                VStack(spacing: 11) {
                    PrimaryButton(title: "Comincio oggi") {
                        Haptics.soft()
                        onStart()
                    }
                    SecondaryTextButton(title: "Mi tengo il giorno libero", action: onKeepFree)
                }
            }
            .padding(.top, 74)
            .padding(.horizontal, AppSpacing.screenHorizontal)
            .padding(.bottom, 44)
        }
    }
}
