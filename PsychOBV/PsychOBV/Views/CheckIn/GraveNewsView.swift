import SwiftUI

/// Fatto grave (Fase 9, passo 7): un lutto, un ricovero, un incidente. «Mi dispiace.», e due
/// strade alla pari, perché decide la persona: «Per oggi niente» (la serie non si muove, come
/// nel giorno libero) o «Una cosa piccola» (cura di sé, conta). Algoritmo.md, sezione 8.
///
/// Sfondo quieto, come Parliamone: dopo una notizia così niente colori (deciso da Daniele,
/// 29 settembre 2026). Se sceglie la cosa piccola, l'obiettivo torna nel check-in di sempre.
/// Copy **di test**, da rivedere anche con la psicologa.
struct GraveNewsView: View {
    let onNothing: () -> Void
    let onSmallThing: () -> Void

    var body: some View {
        ZStack {
            TalkBackdrop()

            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 22) {
                    Text("Mi dispiace.")
                        .font(.app(37, weight: .medium, relativeTo: .title))
                        .fixedSize(horizontal: false, vertical: true)
                        .tracking(-1.5)
                        .foregroundStyle(AppColors.ink)

                    Text("Oggi puoi anche non fare niente. Oppure una cosa piccola, solo per te. Decidi tu.")
                        .font(.app(20, relativeTo: .body))
                        .foregroundStyle(AppColors.secondaryText(0.58))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)

                // Due tasti alla pari: stessa forma, stesso peso. Nessuno dei due è «quello giusto».
                VStack(spacing: 11) {
                    EqualChoiceButton(title: "Per oggi niente", action: onNothing)
                    EqualChoiceButton(title: "Una cosa piccola", action: onSmallThing)
                }
            }
            .padding(.top, 74)
            .padding(.horizontal, AppSpacing.screenHorizontal)
            .padding(.bottom, 44)
        }
    }
}

/// Un tasto di una scelta alla pari: contornato, senza riempimento, uguale al suo vicino.
private struct EqualChoiceButton: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button {
            Haptics.soft()
            action()
        } label: {
            Text(title)
                .font(.app(18, weight: .medium))
                .foregroundStyle(AppColors.ink)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 20)
                .padding(.horizontal, 22)
                .background(
                    RoundedRectangle(cornerRadius: AppSpacing.cardRadius)
                        .strokeBorder(AppColors.ink.opacity(0.3), lineWidth: 1)
                )
                .contentShape(RoundedRectangle(cornerRadius: AppSpacing.cardRadius))
        }
        .buttonStyle(.plain)
    }
}
