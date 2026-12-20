import SwiftUI

/// 7d — la conferma. "Parliamone" in home passa prima da qui, così un tocco involontario
/// non porta dentro. Cambio di registro: niente colori dell'umore, niente macchie in movimento
/// (anche l'unica tenue del design è stata tolta, issue #30).
struct TalkConfirmView: View {
    let onConfirm: () -> Void
    let onCancel: () -> Void

    var body: some View {
        ZStack {
            // Lo stesso fondo di 7a, senza macchie (issue #30).
            TalkBackdrop()

            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 20) {
                    Text("Apro Parliamone?")
                        .font(.app(34, weight: .medium, relativeTo: .title))
                        .fixedSize(horizontal: false, vertical: true)
                        .tracking(-1.2)
                        .foregroundStyle(AppColors.ink)

                    Text("Dentro non c'è niente della tua giornata: nessun obiettivo, nessuna serie. Solo tre modi per farti aiutare adesso.")
                        .font(.app(18, relativeTo: .body))
                        .foregroundStyle(AppColors.secondaryText(0.55))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)

                VStack(spacing: 11) {
                    Button(action: onConfirm) {
                        Text("Sì, apri")
                            .font(.app(18, weight: .medium))
                            .foregroundStyle(AppColors.primaryButtonText)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 20)
                            .padding(.horizontal, 22)
                            .background(AppColors.primaryButtonBackground)
                            .clipShape(RoundedRectangle(cornerRadius: AppSpacing.cardRadius))
                    }
                    .buttonStyle(.plain)

                    Button(action: onCancel) {
                        Text("Ho toccato per sbaglio")
                            .font(.app(16))
                            .foregroundStyle(AppColors.smallText(0.5))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 18)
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
