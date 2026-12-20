import SwiftUI

/// La spiegazione della prima volta, prima del primo check-in del mattino. Compare **una volta
/// sola** e si toglie tenendo premuto, come «Fatto»: è un gesto che chiede un attimo di
/// attenzione, non un pulsante da togliere di mezzo per sbaglio.
///
/// Tono: nessuna istruzione, nessun obbligo. Si dice a cosa serve scrivere come si sta,
/// e che non c'è una risposta giusta.
struct FirstTimeIntroView: View {
    let onDone: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @State private var holdProgress: CGFloat = 0

    var body: some View {
        ZStack {
            AppColors.backgroundAlt.ignoresSafeArea()

            CheckInBackground(mood: nil, dark: colorScheme == .dark, variant: "primavolta")

            VStack(alignment: .leading, spacing: 0) {
                Text("L'INIZIO DEL CAMBIAMENTO")
                    .font(.app(11.5, weight: .medium))
                    .tracking(1.05)
                    .foregroundStyle(AppColors.smallText(0.42))
                    .padding(.top, 16)

                Spacer(minLength: 24)

                VStack(alignment: .leading, spacing: 20) {
                    Text("Qui si comincia dicendo come stai.")
                        .font(.app(35, weight: .medium, relativeTo: .title))
                        .tracking(-1.3)
                        .foregroundStyle(AppColors.ink)
                        .fixedSize(horizontal: false, vertical: true)

                    Text("Non c'è una risposta giusta. Mi serve solo per capire che giornata è oggi.")
                        .font(.app(19, relativeTo: .body))
                        .foregroundStyle(AppColors.secondaryText(0.68))
                        .fixedSize(horizontal: false, vertical: true)

                    Text("Poi ti propongo una cosa piccola da fare, una sola. Se la giornata è già piena, non ti chiedo niente.")
                        .font(.app(19, relativeTo: .body))
                        .foregroundStyle(AppColors.secondaryText(0.68))
                        .fixedSize(horizontal: false, vertical: true)

                    Text("Puoi scrivere due parole, o dettarle. Va bene anche poco.")
                        .font(.app(19, relativeTo: .body))
                        .foregroundStyle(AppColors.secondaryText(0.68))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .riseIn()

                Spacer(minLength: 24)

                HoldToCompleteButton(title: "Tieni premuto per cominciare", progress: $holdProgress) {
                    onDone()
                }
                .riseIn(delay: 0.35)
            }
            .padding(.horizontal, AppSpacing.screenHorizontal)
            .padding(.bottom, 44)
        }
    }
}
