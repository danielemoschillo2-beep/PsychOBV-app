import SwiftUI

/// Tornare indietro trascinando il dito dal bordo sinistro (issue #26).
///
/// Dove c'è la freccia «←» in alto a sinistra ci si aspetta anche il gesto di iOS. Le schermate
/// dell'app però non stanno tutte in una navigazione di sistema: alcune si cambiano a mano (i
/// passi del blocco dell'app, l'orario nell'onboarding), e lì il gesto non esiste. Questo lo
/// aggiunge, uguale per tutte.
extension View {
    /// Trascinando dal bordo sinistro verso destra, fa la stessa cosa della freccia.
    func swipeBack(_ action: @escaping () -> Void) -> some View {
        modifier(SwipeBack(isEnabled: true, action: action))
    }

    /// Come sopra, ma solo quando c'è un passo prima (il primo passo dell'onboarding non ce l'ha).
    func swipeBack(isEnabled: Bool, _ action: @escaping () -> Void) -> some View {
        modifier(SwipeBack(isEnabled: isEnabled, action: action))
    }
}

private struct SwipeBack: ViewModifier {
    let isEnabled: Bool
    let action: () -> Void

    /// Solo dal bordo: un trascinamento che comincia in mezzo alla schermata non è un «indietro».
    private static let edge: CGFloat = 40
    /// Quanto serve trascinare perché si torni indietro.
    private static let distance: CGFloat = 70

    func body(content: Content) -> some View {
        content
            // Insieme agli altri gesti, non al posto loro: la ruota degli orari e gli slider
            // continuano a funzionare come prima.
            .simultaneousGesture(
                DragGesture(minimumDistance: 16, coordinateSpace: .global)
                    .onEnded { value in
                        guard isEnabled,
                              value.startLocation.x <= Self.edge,
                              value.translation.width > Self.distance,
                              // Più in orizzontale che in verticale, altrimenti è un altro gesto.
                              abs(value.translation.height) < value.translation.width else { return }
                        Haptics.soft()
                        action()
                    }
            )
    }
}
