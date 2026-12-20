import SwiftUI

/// I tre punti dello stato di attesa in 3c (`pulseDot`: scala .7 → 1.15, opacità .35 → .95,
/// 1.5s, sfasati di 220ms). Sfocati di 3px come nel design.
///
/// Il colore segue l'umore scelto sul cursore (gli stessi punti dell'Orbita): nel design erano
/// sempre gialli, e dopo aver scelto «pesante» il giallo stonava.
struct PulsingDots: View {
    var color: Color = MoodPalette.dot(.leggero)

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pulsing = false

    var body: some View {
        HStack(spacing: 12) {
            ForEach(0..<3, id: \.self) { index in
                Circle()
                    .fill(color)
                    .frame(width: 14, height: 14)
                    .blur(radius: 3)
                    // Con «Riduci movimento» cambia solo la luce, non la grandezza.
                    .scaleEffect(reduceMotion ? 1 : (pulsing ? 1.15 : 0.7))
                    .opacity(pulsing ? 0.95 : 0.35)
                    .animation(
                        .easeInOut(duration: 0.75)
                        .repeatForever(autoreverses: true)
                        .delay(Double(index) * 0.22),
                        value: pulsing
                    )
            }
        }
        .onAppear { pulsing = true }
    }
}
