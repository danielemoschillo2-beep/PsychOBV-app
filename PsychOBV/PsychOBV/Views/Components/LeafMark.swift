import SwiftUI

/// Una foglia sola, del colore di un mattino (issue #8): in Home, nella pillola, davanti al numero
/// dei giorni («in Home una foglia sola», Daniele, 13 ottobre). È la stessa forma delle foglie
/// dell'albero, col picciolo in basso a sinistra e la punta verso l'alto a destra.
struct LeafMark: View {
    let mood: MoodColor

    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Canvas { context, size in
            let dark = scheme == .dark
            // Misure del disegno della tavola, su un quadrato di 40.
            let k = min(size.width, size.height) / 40
            let slot = TreeGrowth.Grower.slot(segment: 0, base: TreeGrowth.Point(x: 10, y: 35), angle: 40, length: 34,
                                              side: 1, key: 0, layer: 0)
            func at(_ p: TreeGrowth.Point) -> CGPoint { CGPoint(x: p.x * k, y: p.y * k) }
            var blade = Path()
            blade.move(to: at(slot.q))
            blade.addCurve(to: at(slot.tip), control1: at(slot.c1), control2: at(slot.c2))
            blade.addCurve(to: at(slot.q), control1: at(slot.c3), control2: at(slot.c4))
            blade.closeSubpath()
            let family = MoodPalette.family(mood, dark: dark)
            let color = TreeTint(family.dot).mix(TreeTint(family.tones[0]), 0.25)
            context.stroke(Path { $0.move(to: at(slot.base)); $0.addLine(to: at(slot.q)) }, with: .color(AppColors.wood),
                           style: StrokeStyle(lineWidth: 2 * k, lineCap: .round))
            context.fill(blade, with: .color(color.color))
            let vein = slot.vein
            context.stroke(Path { $0.move(to: at(vein.0)); $0.addLine(to: at(vein.1)) },
                           with: .color(AppColors.cream.opacity(dark ? 0.4 : 0.55)),
                           style: StrokeStyle(lineWidth: 1.7 * k, lineCap: .round))
        }
        .accessibilityHidden(true)
    }
}
