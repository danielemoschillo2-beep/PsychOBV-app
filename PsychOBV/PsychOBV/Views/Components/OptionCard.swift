import SwiftUI

/// Carta selezionabile riusabile per le opzioni dell'onboarding (motivazione, giorno di pausa...).
/// Bordo sottile quando selezionata, nessun riempimento colorato (design system).
struct OptionCard: View {
    let title: String
    var subtitleProgress: CGFloat? = nil   // 0...1, per la barra "tempo libero" (2b)
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 10) {
                Text(title)
                    .font(.app(18.5))
                    .foregroundStyle(AppColors.ink)
                    // Con il testo grande la risposta va a capo: tagliata a metà, due risposte
                    // diverse diventavano la stessa frase.
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)

                if let subtitleProgress {
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(AppColors.ink.opacity(0.08))
                            Capsule().fill(AppColors.ink.opacity(0.34))
                                .frame(width: geo.size.width * subtitleProgress)
                        }
                    }
                    .frame(height: 4)
                }
            }
            .padding(.vertical, subtitleProgress != nil ? 19 : 18)
            .padding(.horizontal, 20)
            .background(AppColors.cardBackground)
            .clipShape(RoundedRectangle(cornerRadius: AppSpacing.cardRadius))
            .overlay(
                RoundedRectangle(cornerRadius: AppSpacing.cardRadius)
                    .strokeBorder(AppColors.ink.opacity(isSelected ? 0.62 : 0), lineWidth: 1.5)
            )
        }
        .buttonStyle(CardPressStyle())
    }
}

private struct CardPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .offset(y: configuration.isPressed ? -2 : 0)
            .animation(.timingCurve(0.16, 0.84, 0.28, 1, duration: 0.5), value: configuration.isPressed)
    }
}
