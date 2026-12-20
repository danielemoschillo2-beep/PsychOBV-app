import SwiftUI

/// «Non sostituisce una terapia» (5 ottobre 2026, scelte di Daniele a pop-up): cosa fa l'app e
/// cosa non è. Lo stesso testo in due punti, così non si separano mai:
/// - la prima schermata dell'onboarding, prima di «Cosa ti porta qui?» e fuori dai passi
///   numerati; si toglie tenendo premuto, come la spiegazione della prima volta e «Fatto»;
/// - la voce «Cosa non è» nelle impostazioni, nel gruppo «Quest'app».
///
/// Testo **di test**: va fatto vedere alla psicologa.
enum NotTherapy {
    static let title = "Prima di cominciare"
    /// Il titolo della pagina nelle impostazioni, dove «Prima di cominciare» non ha senso.
    static let settingsTitle = "Non è una terapia."
    static let paragraphs = [
        "Questa app ti dà ogni giorno un piccolo obiettivo da portare avanti, per te.",
        "Non è una terapia e non sostituisce una psicologa, uno psicologo o il tuo medico. Non fa diagnosi e non è un dispositivo medico.",
        "Se stai male da un po', parlane con una di queste persone.",
        "Se sei in pericolo, chiama il 112.",
    ]
}

/// La prima schermata dell'onboarding.
struct NotTherapyStepView: View {
    let onDone: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @State private var holdProgress: CGFloat = 0

    var body: some View {
        ZStack {
            AppColors.backgroundAlt.ignoresSafeArea()

            CheckInBackground(mood: nil, dark: colorScheme == .dark, variant: "avviso")

            VStack(alignment: .leading, spacing: 0) {
                Spacer(minLength: 24)

                // Con il testo grande non sta in una schermata: allora scorre, e in fondo sfuma
                // (come le impostazioni), così si vede che c'è dell'altro sotto.
                ViewThatFits(in: .vertical) {
                    text
                    ScrollView(showsIndicators: false) {
                        text.padding(.bottom, 48)
                    }
                    .mask {
                        LinearGradient(stops: [.init(color: .black, location: 0.85),
                                               .init(color: .clear, location: 1)],
                                       startPoint: .top, endPoint: .bottom)
                    }
                }
                .riseIn()

                Spacer(minLength: 24)

                HoldToCompleteButton(title: "Tieni premuto: ho capito", progress: $holdProgress) {
                    onDone()
                }
                .riseIn(delay: 0.35)
            }
            .padding(.horizontal, AppSpacing.screenHorizontal)
            .padding(.bottom, 44)
        }
    }

    private var text: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text(NotTherapy.title)
                .font(.app(35, weight: .medium, relativeTo: .title))
                .tracking(-1.3)
                .foregroundStyle(AppColors.ink)
                .fixedSize(horizontal: false, vertical: true)

            ForEach(NotTherapy.paragraphs, id: \.self) { paragraph in
                Text(paragraph)
                    .font(.app(19, relativeTo: .body))
                    .foregroundStyle(AppColors.secondaryText(0.68))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
