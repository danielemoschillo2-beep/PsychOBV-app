import SwiftUI

/// Pulsante primario: fondo inchiostro pieno. Stato hover/press: `translateY(-2px)` (design system).
///
/// `isOn` falso = spento (non si può ancora andare avanti). Nel chiaro è il tasto al 40%, come
/// nel design. Al buio il tasto chiaro al 40% diventava un lastrone grigio, uguale a «Piena,
/// troppo» accanto: lì resta solo il contorno (issue #28). Chi lo usa mette anche `.disabled`.
struct PrimaryButton: View {
    let title: String
    var isOn = true
    let action: () -> Void

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let outline = !isOn && colorScheme == .dark

        Button(action: action) {
            Text(title)
                .font(.app(17, weight: .medium))
                .foregroundStyle(outline ? AppColors.secondaryText(0.4) : AppColors.primaryButtonText)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 19)
                .padding(.horizontal, 22)
                .background(outline ? Color.clear : AppColors.primaryButtonBackground)
                .clipShape(RoundedRectangle(cornerRadius: AppSpacing.cardRadius))
                .overlay {
                    if outline {
                        RoundedRectangle(cornerRadius: AppSpacing.cardRadius)
                            .strokeBorder(AppColors.ink.opacity(0.22), lineWidth: 1.5)
                    }
                }
        }
        .buttonStyle(PressableButtonStyle())
        .opacity(isOn || outline ? 1 : 0.4)
    }
}

/// Azione secondaria, testo semplice senza sfondo — es. "Non ho nessuno da mettere".
struct SecondaryTextButton: View {
    let title: String
    /// L'inchiostro, come in `AppColors.secondaryText`. Più scuro dove sta sui colori forti
    /// (il cursore dell'umore).
    var ink = 0.45
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.app(16))
                .foregroundStyle(AppColors.secondaryText(ink))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 16)
                .padding(.horizontal, 22)
        }
    }
}

private struct PressableButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .offset(y: configuration.isPressed ? -2 : 0)
            .animation(.timingCurve(0.16, 0.84, 0.28, 1, duration: 0.45), value: configuration.isPressed)
    }
}
