import SwiftUI

/// 10d — giorno di pausa. Nessun obiettivo, la serie non si muove.
struct PauseDayView: View {
    let weekdayName: String
    /// Il giorno di pausa può arrivare **prima** del cursore (lo decide il router all'apertura):
    /// in quel caso non c'è umore e resta il beige, com'era.
    var mood: MoodColor? = nil
    var valence: Double? = nil
    let onAccept: () -> Void
    let onTellHow: () -> Void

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
                    Text("Oggi è il tuo giorno libero.")
                        .font(.app(37, weight: .medium, relativeTo: .title))
                        .fixedSize(horizontal: false, vertical: true)
                        .tracking(-1.5)
                        .foregroundStyle(AppColors.ink)

                    Text("Oggi niente da fare, e i tuoi giorni di fila restano come sono. Puoi dirmi lo stesso come stai, ma non serve.")
                        .font(.app(20, relativeTo: .body))
                        .foregroundStyle(AppColors.secondaryText(0.58))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)

                VStack(spacing: 11) {
                    PrimaryButton(title: "Ci vediamo domani", action: onAccept)

                    Button(action: onTellHow) {
                        Text("Ti dico come sto")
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
