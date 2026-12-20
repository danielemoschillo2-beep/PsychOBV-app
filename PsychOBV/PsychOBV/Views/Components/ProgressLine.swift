import SwiftUI

/// La barretta di avanzamento in alto (onboarding e check-in del mattino).
///
/// Ogni schermata ha la sua barretta, quindi senza aiuto passando da una all'altra la linea
/// cambierebbe di colpo. Qui invece **parte da dove era rimasta** (`from`) e si allunga fino al
/// punto della schermata nuova, così si vede avanzare. Il salto più grande è il primo giorno,
/// quando il cursore dell'umore non c'è e dal racconto si va dritti alla risposta.
struct ProgressLine: View {
    /// Dove arriva, 0…1.
    let progress: CGFloat
    /// Dove si trovava nella schermata prima.
    let from: CGFloat

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown: CGFloat

    init(progress: CGFloat, from: CGFloat) {
        self.progress = progress
        self.from = from
        _shown = State(initialValue: from)
    }

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(AppColors.ink.opacity(0.09))
                Capsule().fill(AppColors.ink.opacity(0.42))
                    .frame(width: geo.size.width * min(max(shown, 0), 1))
            }
        }
        .frame(height: 3)
        .onAppear {
            guard shown != progress else { return }
            if reduceMotion {
                shown = progress
                return
            }
            // Parte subito, insieme al cambio di schermata: con un'attesa sembrava in ritardo
            // rispetto al tocco (provato sul telefono, settembre 2026).
            withAnimation(Self.animation) { shown = progress }
        }
        .onChange(of: progress) { _, new in
            withAnimation(Self.animation) { shown = new }
        }
        .accessibilityHidden(true)
    }

    private static let animation = Animation.timingCurve(0.16, 0.84, 0.28, 1, duration: 0.7)
}
