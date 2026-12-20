import SwiftUI

/// `riseIn` del design system: 0.78s `cubic-bezier(.16,.84,.28,1)`;
/// da `translateY(14px) scale(.985) blur(6px)` opacità 0 alla posizione naturale e nitida.
/// Il blur si risolve al 60% della durata — qui reso con una durata più corta sul solo blur.
struct RiseIn: ViewModifier {
    let delay: Double
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appeared = false

    func body(content: Content) -> some View {
        content
            .opacity(appeared ? 1 : 0)
            // Con «Riduci movimento» compare e basta: niente salita, niente messa a fuoco.
            .scaleEffect(appeared || reduceMotion ? 1 : 0.985)
            .offset(y: appeared || reduceMotion ? 0 : 14)
            .blur(radius: appeared || reduceMotion ? 0 : 6)
            .onAppear {
                withAnimation(.timingCurve(0.16, 0.84, 0.28, 1, duration: 0.78).delay(delay)) {
                    appeared = true
                }
            }
    }
}

extension View {
    func riseIn(delay: Double = 0) -> some View {
        modifier(RiseIn(delay: delay))
    }
}
