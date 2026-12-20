import SwiftUI

/// Layout comune a tutti i passi dell'onboarding: freccia indietro e barra avanzamento, titolo,
/// sottotitolo, contenuto centrale, pulsante primario in fondo, azione secondaria opzionale.
/// Margini/spaziature come da design system (28px orizzontali, 74px dall'alto).
struct OnboardingStepScaffold<Content: View>: View {
    let step: Int
    let total: Int
    let title: String
    let subtitle: String
    @ViewBuilder var content: Content
    let primaryTitle: String
    let primaryEnabled: Bool
    let primaryAction: () -> Void
    var secondaryTitle: String? = nil
    var secondaryAction: (() -> Void)? = nil
    var background: Color = AppColors.backgroundAlt
    /// Il passo prima (issue #36): la freccia «←» e il trascinamento dal bordo sinistro.
    /// `nil` nel primo passo.
    var onBack: (() -> Void)? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 28) {
            // Alla stessa altezza del passo col cursore (2c): passando dall'uno all'altro la
            // freccia e la barra non saltano.
            OnboardingHeader(step: step, total: total, onBack: onBack)
                .padding(.top, 15)

            // Con il testo grande la domanda va a capo invece di finire in «…»: è la domanda,
            // non può essere quella che si taglia.
            VStack(alignment: .leading, spacing: 10) {
                Text(title)
                    .font(.app(34, weight: .medium, relativeTo: .title))
                    .fixedSize(horizontal: false, vertical: true)
                    .foregroundStyle(AppColors.ink)
                Text(subtitle)
                    .font(.app(16.5, relativeTo: .subheadline))
                    .fixedSize(horizontal: false, vertical: true)
                    .foregroundStyle(AppColors.smallText(0.56))
            }

            content

            Spacer(minLength: 0)

            VStack(spacing: 4) {
                PrimaryButton(title: primaryTitle, isOn: primaryEnabled, action: primaryAction)
                    .disabled(!primaryEnabled)

                if let secondaryTitle, let secondaryAction {
                    SecondaryTextButton(title: secondaryTitle, action: secondaryAction)
                }
            }
        }
        .padding(.horizontal, AppSpacing.screenHorizontal)
        .padding(.bottom, 40)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(background)
        // Alcuni passi hanno lo sfondo trasparente, sopra le macchie: senza questo il dito
        // dal bordo cadrebbe nel vuoto e il gesto non partirebbe.
        .contentShape(Rectangle())
        .swipeBack(isEnabled: onBack != nil) { onBack?() }
    }
}
