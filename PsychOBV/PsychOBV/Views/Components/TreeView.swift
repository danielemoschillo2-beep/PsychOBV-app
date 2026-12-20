import SwiftUI

/// L'albero di una persona (issue #8), disegnato come nella tavola (`tavole/albero-8/gen11.py`,
/// funzione `draw`): terra in sezione che sfuma ai lati, radici, tronco che si apre in basso, rami
/// che si assottigliano, foglie col picciolo e la nervatura, più scure dentro la chioma e in basso.
/// Prima del primo «Fatto», un germoglio chiuso che spunta dalla terra.
///
/// La festa gli chiede di far nascere la foglia di oggi (`newLeaf`): una gemma che si apre; poi le
/// foglie si muovono appena (`sway`). Il legno si disegna una volta sola e non si ridisegna a ogni
/// fotogramma.
struct TreeView: View {
    let tree: TreeGrowth.Tree
    /// Quanto può ingrandire, in punti per unità dell'albero ogni 250 punti di larghezza. Un albero
    /// piccolo si ferma qui; uno grande si rimpicciolisce per starci tutto.
    var zoom = TreeView.standardZoom
    /// La foglia di oggi, l'ultima della serie, mentre nasce: 0 non c'è ancora, poi una gemma che si
    /// apre, 1 aperta. `nil`: nessuna foglia nasce, l'albero com'è.
    var newLeaf: Double?
    /// Le foglie si muovono appena, ognuna col suo ritmo (Daniele, 15 ottobre: sì, nella festa dopo
    /// che la foglia di oggi è nata). 0 ferme, 1 del tutto; in mezzo mentre comincia, così niente
    /// scatta. Mai con «Riduci movimento».
    var sway: Double = 0
    /// Lo slancio perso (10b): le foglie e i boccioli della serie si staccano e cadono. 0 l'albero
    /// com'è, 1 restano tronco, rami e radici. `nil`: niente cade. Con «Riduci movimento» le foglie
    /// svaniscono sul posto.
    var falling: Double?
    var showsSlots = false

    static let standardZoom = 3.4

    /// L'inquadratura della festa: il germoglio da vicino, poi si allarga piano finché l'albero non
    /// riempie lo spazio, verso i due mesi.
    static func growingZoom(pieces: Int) -> Double { 3.4 + 8.6 * exp(-Double(pieces) / 22) }

    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let dark = scheme == .dark
        let hidesNewest = newLeaf != nil && !tree.leaves.isEmpty
        ZStack {
            if let falling {
                // Il legno fermo, senza boccioli; foglie e boccioli che cadono, a ogni fotogramma.
                TreeCanvas(tree: tree, zoom: zoom, dark: dark, part: .bare, hidesNewest: false,
                           showsSlots: false, sway: nil)
                    .equatable()
                Canvas { context, size in
                    guard tree.pieces > 0 else { return }
                    let layout = TreeLayout(tree: tree, size: size, zoom: zoom)
                    TreePainter.falling(tree, progress: falling, layout: layout, size: size, dark: dark,
                                        inPlace: reduceMotion, in: &context)
                }
            } else if sway > 0 && !reduceMotion {
                // Il legno fermo; le foglie, che si muovono, a ogni fotogramma.
                TreeCanvas(tree: tree, zoom: zoom, dark: dark, part: .wood, hidesNewest: hidesNewest,
                           showsSlots: showsSlots, sway: nil)
                    .equatable()
                TimelineView(.animation(minimumInterval: 1 / 30)) { timeline in
                    let moving = TreePainter.Sway(time: timeline.date.timeIntervalSinceReferenceDate, amount: sway)
                    // Uno sopra l'altro: senza lo ZStack il TimelineView li mette in colonna.
                    ZStack {
                        TreeCanvas(tree: tree, zoom: zoom, dark: dark, part: .leaves, hidesNewest: hidesNewest,
                                   showsSlots: false, sway: moving)
                        newLeafCanvas(dark: dark, sway: moving)
                    }
                }
            } else {
                TreeCanvas(tree: tree, zoom: zoom, dark: dark, part: .all, hidesNewest: hidesNewest,
                           showsSlots: showsSlots, sway: nil)
                    .equatable()
                newLeafCanvas(dark: dark, sway: nil)
            }
        }
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func newLeafCanvas(dark: Bool, sway: TreePainter.Sway?) -> some View {
        if let newLeaf, !tree.leaves.isEmpty {
            Canvas { context, size in
                let layout = TreeLayout(tree: tree, size: size, zoom: zoom)
                TreePainter.newLeaf(tree, progress: newLeaf, layout: layout, dark: dark, sway: sway, in: &context)
            }
        }
    }

    /// Dove sta la base della foglia di oggi in una vista di questa misura: lì scorrono i colori
    /// della festa prima che la gemma si apra.
    static func newLeafPoint(_ tree: TreeGrowth.Tree, size: CGSize, zoom: Double) -> CGPoint? {
        guard tree.pieces > 0, let leaf = tree.leaves.last else { return nil }
        return TreeLayout(tree: tree, size: size, zoom: zoom).crown(tree.slots[leaf.slot].base)
    }
}

/// L'albero, o una sua parte. Fermo, si ridisegna solo se cambia qualcosa.
private struct TreeCanvas: View, Equatable {
    /// `bare`: terra e legno, senza boccioli né foglie (lo slancio perso).
    enum Part { case all, wood, leaves, bare }

    let tree: TreeGrowth.Tree
    let zoom: Double
    let dark: Bool
    let part: Part
    let hidesNewest: Bool
    let showsSlots: Bool
    /// Le foglie che si muovono; `nil` ferme.
    let sway: TreePainter.Sway?

    var body: some View {
        Canvas { context, size in
            if tree.pieces == 0 {
                if part != .leaves { TreePainter.sprout(in: &context, size: size, dark: dark) }
                return
            }
            let layout = TreeLayout(tree: tree, size: size, zoom: zoom)
            if part != .leaves {
                TreePainter.ground(layout, size: size, dark: dark, in: &context)
                TreePainter.wood(tree, layout: layout, in: &context)
                if showsSlots {
                    for slot in tree.slots {
                        context.stroke(TreePainter.blade(slot, layout), with: .color(AppColors.ink.opacity(0.12)), lineWidth: 0.6)
                    }
                }
                if part != .bare { TreePainter.buds(tree, layout: layout, in: &context) }
            }
            if part == .all || part == .leaves {
                TreePainter.leaves(tree, layout: layout, dark: dark, hidesNewest: hidesNewest, sway: sway, in: &context)
            }
        }
    }
}

/// L'inquadratura: dove va ogni punto dell'albero nella vista. Come in `gen11.py`: tutto il legno, i
/// posti delle foglie e le radici ci stanno dentro, con un margine.
struct TreeLayout {
    let scale: Double
    let ox: Double
    let oy: Double
    /// La chioma sta sopra il tronco: le sue `y` si spostano su di tanto.
    let lift: Double
    let minX: Double
    let maxX: Double
    let maxY: Double

    init(tree: TreeGrowth.Tree, size: CGSize, zoom: Double) {
        let lift = -tree.trunkHeight
        var xs: [Double] = [-6, 6], ys: [Double] = [0]
        for (segment, f) in zip(tree.segments, tree.fractions) {
            let part = segment.part(f)
            xs += [part.to.x, part.from.x]
            ys.append(part.to.y + lift)
        }
        for slot in tree.slots {
            let d = TreeGrowth.direction(slot.angle)
            xs.append(slot.base.x + slot.length * d.x)
            ys.append(slot.base.y + lift + slot.length * d.y)
        }
        for root in tree.roots {
            for p in root.points { xs.append(p.x); ys.append(p.y) }
        }
        let w = Double(size.width), h = Double(size.height)
        let minX = xs.min() ?? -6, maxX = xs.max() ?? 6, minY = ys.min() ?? 0, maxY = (ys.max() ?? 0) + 2.5
        let m = w * 0.05
        let s = min((w - 2 * m) / (maxX - minX), (h - 2 * m) / (maxY - minY), zoom * w / 250)
        scale = s
        ox = w / 2 - (minX + maxX) / 2 * s
        oy = h - m - maxY * s - ((h - 2 * m) - (maxY - minY) * s) * 0.5
        self.lift = lift
        self.minX = minX
        self.maxX = maxX
        self.maxY = maxY
    }

    func at(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: ox + x * scale, y: oy + y * scale) }
    /// Un punto della chioma (sopra il tronco).
    func crown(_ p: TreeGrowth.Point) -> CGPoint { at(p.x, p.y + lift) }
    /// Un punto della terra (le radici).
    func ground(_ p: TreeGrowth.Point) -> CGPoint { at(p.x, p.y) }
}

/// I pezzi del disegno.
private enum TreePainter {
    /// Le foglie che si muovono: il tempo e quanto (0…1).
    struct Sway: Equatable {
        let time: Double
        let amount: Double

        /// Di quanto gira una foglia adesso, in gradi: ognuna col suo ritmo, appena. Un filo d'aria,
        /// non vento.
        func rotation(_ slot: TreeGrowth.Slot) -> Double {
            let phase = slot.layer * 2 * .pi
            return amount * 2.4 * sin(time * 1.3 + phase) * (0.65 + 0.35 * sin(time * 0.41 + slot.layer * 11))
        }
    }

    // MARK: Terra, radici, legno

    static func ground(_ layout: TreeLayout, size: CGSize, dark: Bool, in context: inout GraphicsContext) {
        let wg = (layout.maxX - layout.minX) / 2 + 8, depth = layout.maxY + 4
        func surface(_ x: Double) -> Double { 0.35 * sin(x * 0.23 + 1) + 0.25 * sin(x * 0.57 + 0.4) }
        var band = Path()
        for i in 0...40 {
            let x = -wg + Double(i) * (2 * wg) / 40
            i == 0 ? band.move(to: layout.at(x, surface(x))) : band.addLine(to: layout.at(x, surface(x)))
        }
        var soil = band
        soil.addLine(to: layout.at(wg, depth))
        soil.addLine(to: layout.at(-wg, depth))
        soil.closeSubpath()
        context.drawLayer { layer in
            layer.fill(soil, with: soilGradient(from: layout.at(0, 0), to: layout.at(0, depth), dark: dark))
            layer.stroke(band, with: .color(AppColors.soilLine), style: StrokeStyle(lineWidth: 1.2, lineCap: .round))
            fadeSides(&layer, size: size, from: layout.at(-wg, 0).x, to: layout.at(wg, 0).x)
        }
    }

    /// La terra sfuma verso il basso.
    private static func soilGradient(from: CGPoint, to: CGPoint, dark: Bool) -> GraphicsContext.Shading {
        .linearGradient(Gradient(stops: [.init(color: AppColors.soil.opacity(dark ? 0.75 : 0.95), location: 0),
                                         .init(color: AppColors.soil.opacity(0.45), location: 0.55),
                                         .init(color: AppColors.soil.opacity(0), location: 1)]),
                        startPoint: from, endPoint: to)
    }

    /// E sfuma anche ai lati: si cancella con un gradiente nero ai bordi.
    private static func fadeSides(_ layer: inout GraphicsContext, size: CGSize, from: CGFloat, to: CGFloat) {
        layer.blendMode = .destinationOut
        // Mai oltre il disegno: nella festa l'albero è grande e la terra esce dalla tela, che la
        // tagliava di netto prima che fosse sfumata.
        let start = max(from, 0), end = min(to, size.width)
        layer.fill(Path(CGRect(origin: .zero, size: size)), with: .linearGradient(
            Gradient(stops: [.init(color: .black, location: 0), .init(color: .clear, location: 0.2),
                             .init(color: .clear, location: 0.8), .init(color: .black, location: 1)]),
            startPoint: CGPoint(x: start, y: 0), endPoint: CGPoint(x: end, y: 0)))
    }

    static func wood(_ tree: TreeGrowth.Tree, layout: TreeLayout, in context: inout GraphicsContext) {
        let s = layout.scale
        // Le radici: grosse all'attacco, sottili in punta.
        for root in tree.roots {
            let n = root.points.count
            for j in 0..<max(n - 1, 0) {
                let u = Double(j) / Double(max(n - 1, 1))
                let width = max(0.45, (root.width * tree.rootScale * pow(1 - u, 0.85) + tree.rootTip) * s)
                context.stroke(Path { p in
                    p.move(to: layout.ground(root.points[j]))
                    p.addLine(to: layout.ground(root.points[j + 1]))
                }, with: .color(AppColors.wood.opacity(0.88)), style: StrokeStyle(lineWidth: width, lineCap: .round))
            }
        }

        // Il tronco, che si apre in basso.
        if tree.trunkHeight > 0 {
            let wt = tree.trunkWidth, wb = wt * 1.25, flare = wt * 0.6
            var trunk = Path()
            trunk.move(to: layout.at(-wb / 2 - flare, 1.4))
            trunk.addQuadCurve(to: layout.at(-wb / 2 + 0.05, -3.2), control: layout.at(-wb / 2, -1.2))
            trunk.addLine(to: layout.at(-wt / 2, layout.lift))
            trunk.addLine(to: layout.at(wt / 2, layout.lift))
            trunk.addLine(to: layout.at(wb / 2 - 0.05, -3.2))
            trunk.addQuadCurve(to: layout.at(wb / 2 + flare, 1.4), control: layout.at(wb / 2, -1.2))
            trunk.closeSubpath()
            context.fill(trunk, with: .color(AppColors.wood))
        }

        // I rami, dai più grossi.
        let order = tree.segments.indices.sorted { (tree.width($0), -$0) > (tree.width($1), -$1) }
        for i in order {
            let part = tree.segments[i].part(tree.fractions[i])
            context.stroke(Path { p in
                p.move(to: layout.crown(part.from))
                p.addQuadCurve(to: layout.crown(part.to), control: layout.crown(part.control))
            }, with: .color(AppColors.wood), style: StrokeStyle(lineWidth: max(0.55, tree.width(i) * s), lineCap: .round))
        }
    }

    /// I boccioli dei giorni di riposo.
    static func buds(_ tree: TreeGrowth.Tree, layout: TreeLayout, in context: inout GraphicsContext) {
        for b in tree.buds {
            let c = layout.crown(tree.slots[b].bud)
            let r = max(1.3, TreeGrowth.budRadius * layout.scale)
            context.stroke(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)),
                           with: .color(AppColors.rest), lineWidth: 1)
        }
    }

    // MARK: Foglie

    static func blade(_ slot: TreeGrowth.Slot, _ layout: TreeLayout) -> Path {
        var p = Path()
        p.move(to: layout.crown(slot.q))
        p.addCurve(to: layout.crown(slot.tip), control1: layout.crown(slot.c1), control2: layout.crown(slot.c2))
        p.addCurve(to: layout.crown(slot.q), control1: layout.crown(slot.c3), control2: layout.crown(slot.c4))
        p.closeSubpath()
        return p
    }

    /// Da dove viene la luce: le foglie verso il centro della chioma e in basso sono più scure.
    struct Light {
        let center: CGPoint
        let radius: CGFloat
        let top: CGFloat
        let bottom: CGFloat

        init(_ tree: TreeGrowth.Tree, layout: TreeLayout) {
            let positions = tree.leaves.map { layout.crown(tree.slots[$0.slot].base) }
            let count = CGFloat(max(positions.count, 1))
            let center = CGPoint(x: positions.map(\.x).reduce(0, +) / count, y: positions.map(\.y).reduce(0, +) / count)
            self.center = center
            radius = max(positions.map { hypot($0.x - center.x, $0.y - center.y) }.max() ?? 1, 1)
            top = positions.map(\.y).min() ?? 0
            bottom = positions.map(\.y).max() ?? 0
        }

        func tint(_ slot: TreeGrowth.Slot, mood: MoodColor, at p: CGPoint, dark: Bool) -> TreeTint {
            let inner = 1 - min(1, hypot(p.x - center.x, p.y - center.y) / radius)
            let low = (p.y - top) / max(bottom - top, 1)
            let shade = Double(0.5 * inner + 0.35 * low) + (slot.layer < 0.4 ? 0.15 : 0)
            let family = MoodPalette.family(mood, dark: dark)
            let base = TreeTint(family.dot).mix(TreeTint(family.tones[0]), 0.25)
            let cream = TreeTint(dark ? AppColors.Dark.cream : AppColors.Light.cream)
            let shadow = TreeTint(dark ? AppColors.Dark.background : AppColors.Light.leafShadow)
            return dark
                ? base.mix(cream, 0.12 * (1 - shade)).mix(shadow, 0.3 * shade)
                : base.mix(cream, 0.18 * (1 - shade)).mix(shadow, 0.22 * shade)
        }
    }

    static func leaves(_ tree: TreeGrowth.Tree, layout: TreeLayout, dark: Bool, hidesNewest: Bool, sway: Sway?,
                       in context: inout GraphicsContext) {
        guard !tree.leaves.isEmpty else { return }
        let light = Light(tree, layout: layout)
        let shown = hidesNewest ? tree.leaves.dropLast() : tree.leaves[...]
        for leaf in shown.sorted(by: { tree.slots[$0.slot].layer < tree.slots[$1.slot].layer }) {
            let slot = tree.slots[leaf.slot]
            draw(slot, mood: leaf.mood, layout: layout, light: light, dark: dark,
                 rotation: sway?.rotation(slot) ?? 0, in: &context)
        }
    }

    /// Una foglia; `rotation` (gradi) e `scale` la girano e la ingrandiscono intorno alla sua base.
    static func draw(_ slot: TreeGrowth.Slot, mood: MoodColor, layout: TreeLayout, light: Light, dark: Bool,
                     rotation: Double = 0, scale: Double = 1, opacity: Double = 1, in context: inout GraphicsContext) {
        let base = layout.crown(slot.base)
        var c = context
        c.opacity = opacity
        if rotation != 0 || scale != 1 {
            c.translateBy(x: base.x, y: base.y)
            c.rotate(by: .degrees(rotation))
            c.scaleBy(x: scale, y: scale)
            c.translateBy(x: -base.x, y: -base.y)
        }
        let l = slot.length * layout.scale * scale
        c.stroke(Path { $0.move(to: base); $0.addLine(to: layout.crown(slot.q)) },
                 with: .color(AppColors.wood), style: StrokeStyle(lineWidth: max(0.4, l * 0.05) / scale, lineCap: .round))
        c.fill(blade(slot, layout), with: .color(light.tint(slot, mood: mood, at: base, dark: dark).color))
        if l > 6 {
            let vein = slot.vein
            c.stroke(Path { $0.move(to: layout.crown(vein.0)); $0.addLine(to: layout.crown(vein.1)) },
                     with: .color(AppColors.cream.opacity(dark ? 0.35 : 0.5)),
                     style: StrokeStyle(lineWidth: max(0.35, l * 0.045) / scale, lineCap: .round))
        }
    }

    /// Lo slancio perso, come nella tavola (`gen4.py`, `mode='falling'`): ogni foglia si stacca
    /// quando vuole, nella prima metà abbondante della scena, scende ondeggiando e girando, e sparisce
    /// prima di toccare terra. I boccioli dei giorni di riposo cadono con lei. Sempre uguale per lo
    /// stesso albero. `inPlace` («Riduci movimento»): tutto svanisce dov'è, senza muoversi.
    static func falling(_ tree: TreeGrowth.Tree, progress p: Double, layout: TreeLayout, size: CGSize, dark: Bool,
                        inPlace: Bool, in context: inout GraphicsContext) {
        let ground = Double(layout.at(0, 0).y)
        let k = Double(size.width) / 300
        let light = Light(tree, layout: layout)

        /// Quanto è avanti la caduta di un pezzo: 0 ancora attaccato, 1 sparito.
        func fall(_ i: Int) -> Double {
            inPlace ? clamp(p) : clamp((p - noise(i, 1) * 0.55) / 0.45)
        }
        /// Dove va e come gira un pezzo che cade dal punto `base`.
        func moved(_ c: inout GraphicsContext, base: CGPoint, i: Int, f: Double) {
            let drop = (ground - Double(base.y)) * pow(f, 1.4)
            let dx = ((noise(i, 2) * 2 - 1) * 16 * f + sin(f * 6 + Double(i)) * 3 * f) * k
            c.translateBy(x: base.x + dx, y: base.y + drop)
            c.rotate(by: .degrees((noise(i, 3) * 2 - 1) * 150 * f))
            c.translateBy(x: -base.x, y: -base.y)
        }

        for b in tree.buds {
            let i = 10_000 + b
            let f = fall(i)
            let opacity = inPlace ? 1 - f : 1 - pow(f, 1.6)
            guard opacity > 0.03 else { continue }
            var c = context
            c.opacity = opacity
            let center = layout.crown(tree.slots[b].bud)
            if !inPlace, f > 0 { moved(&c, base: center, i: i, f: f) }
            let r = max(1.3, TreeGrowth.budRadius * layout.scale)
            c.stroke(Path(ellipseIn: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2)),
                     with: .color(AppColors.rest), lineWidth: 1)
        }

        let order = tree.leaves.indices.sorted { tree.slots[tree.leaves[$0].slot].layer < tree.slots[tree.leaves[$1].slot].layer }
        for i in order {
            let leaf = tree.leaves[i]
            let slot = tree.slots[leaf.slot]
            let f = fall(i)
            if f == 0 {
                draw(slot, mood: leaf.mood, layout: layout, light: light, dark: dark, in: &context)
                continue
            }
            if inPlace {
                draw(slot, mood: leaf.mood, layout: layout, light: light, dark: dark, opacity: 1 - f, in: &context)
                continue
            }
            // Staccata: solo la lamina, senza picciolo, che si spegne scendendo.
            let opacity = 1 - pow(f, 1.6)
            guard opacity > 0.03 else { continue }
            let base = layout.crown(slot.base)
            var c = context
            c.opacity = opacity
            moved(&c, base: base, i: i, f: f)
            c.fill(blade(slot, layout), with: .color(light.tint(slot, mood: leaf.mood, at: base, dark: dark).color))
        }
    }

    /// Un numero fra 0 e 1 che dipende solo da `i` e `salt`: la stessa scena ogni volta.
    private static func noise(_ i: Int, _ salt: Int) -> Double {
        let x = sin(Double(i) * 12.9898 + Double(salt) * 78.233) * 43758.5453
        return x - x.rounded(.down)
    }

    /// La foglia di oggi che nasce: un alone, una gemma chiusa che spunta sul ramo, poi la foglia che
    /// si apre girando un po' e allargandosi fino alla sua misura.
    static func newLeaf(_ tree: TreeGrowth.Tree, progress p: Double, layout: TreeLayout, dark: Bool, sway: Sway?,
                        in context: inout GraphicsContext) {
        guard let leaf = tree.leaves.last, p > 0 else { return }
        let slot = tree.slots[leaf.slot]
        let base = layout.crown(slot.base)
        let family = MoodPalette.family(leaf.mood, dark: dark)
        let length = slot.length * layout.scale
        let bud = clamp(p / 0.3)
        let open = clamp((p - 0.25) / 0.75)

        // L'alone, finché nasce.
        if p < 1 {
            let r = max(10, length * 0.95)
            context.fill(Path(ellipseIn: CGRect(x: base.x - r, y: base.y - r, width: r * 2, height: r * 2)),
                         with: .radialGradient(Gradient(colors: [Color(hex: family.tones[0]).opacity(0.45 * sin(.pi * p)),
                                                                 Color(hex: family.tones[0]).opacity(0)]),
                                               center: base, startRadius: 0, endRadius: r))
        }

        // La gemma chiusa, nella direzione della foglia.
        if open < 1 {
            let g = max(2.4, length * 0.24) * easeOut(bud)
            var c = context
            c.opacity = 1 - open
            c.translateBy(x: base.x, y: base.y)
            c.rotate(by: .degrees(slot.angle))
            let gem = TreeTint(family.dot).mix(TreeTint(dark ? AppColors.Dark.cream : AppColors.Light.cream), 0.22)
            c.fill(Path(ellipseIn: CGRect(x: -g * 0.3, y: -g, width: g * 0.6, height: g)), with: .color(gem.color))
        }

        // La foglia che si apre.
        if open > 0 {
            let e = easeOut(open)
            draw(slot, mood: leaf.mood, layout: layout, light: Light(tree, layout: layout), dark: dark,
                 rotation: -slot.side * 32 * (1 - e) + (sway?.rotation(slot) ?? 0), scale: 0.2 + 0.8 * e,
                 opacity: clamp(open * 3), in: &context)
        }
    }

    // MARK: Il germoglio

    /// Prima del primo «Fatto»: un germoglio che spunta dalla terra, chiuso.
    static func sprout(in context: inout GraphicsContext, size: CGSize, dark: Bool) {
        let k = min(size.width / 250, size.height / 227)
        let gy = size.height * 0.62, cx = size.width / 2
        var line = Path()
        line.move(to: CGPoint(x: 0, y: gy))
        line.addQuadCurve(to: CGPoint(x: size.width, y: gy), control: CGPoint(x: cx, y: gy - 3 * k))
        context.drawLayer { layer in
            layer.fill(Path(CGRect(x: 0, y: gy, width: size.width, height: size.height - gy)),
                       with: soilGradient(from: CGPoint(x: 0, y: gy), to: CGPoint(x: 0, y: size.height), dark: dark))
            layer.stroke(line, with: .color(AppColors.soilLine), lineWidth: 1.2)
            fadeSides(&layer, size: size, from: 0, to: size.width)
        }
        func at(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: cx + x * k, y: gy + y * k) }
        // Il fusticino piegato, con la testa ancora chiusa.
        context.stroke(Path { p in
            p.move(to: at(0, 0))
            p.addCurve(to: at(7, -24), control1: at(-1, -14), control2: at(2, -22))
        }, with: .color(AppColors.wood), style: StrokeStyle(lineWidth: 2.6 * k, lineCap: .round))
        let head = TreeTint(MoodPalette.family(.nonSaprei, dark: dark).dot)
            .mix(TreeTint(dark ? AppColors.Dark.wood : AppColors.Light.wood), 0.35)
        let c = at(9, -23)
        context.fill(Path(ellipseIn: CGRect(x: -4.2 * k, y: -2.8 * k, width: 8.4 * k, height: 5.6 * k))
            .applying(CGAffineTransform(rotationAngle: 25 * .pi / 180))
            .applying(CGAffineTransform(translationX: c.x, y: c.y)), with: .color(head.color))
        context.stroke(Path { p in
            p.move(to: at(0, 1)); p.addLine(to: at(-3, 9))
            p.move(to: at(0, 1)); p.addLine(to: at(4, 7))
        }, with: .color(AppColors.wood.opacity(0.8)), style: StrokeStyle(lineWidth: k, lineCap: .round))
    }

    private static func clamp(_ x: Double) -> Double { min(max(x, 0), 1) }
    private static func easeOut(_ x: Double) -> Double { 1 - pow(1 - x, 3) }
}

/// Un colore da mescolare, per le sfumature delle foglie e della settimana.
struct TreeTint {
    var r: Double
    var g: Double
    var b: Double

    init(_ hex: String) {
        (r, g, b) = HexColor.channels(hex)
    }

    private init(r: Double, g: Double, b: Double) {
        self.r = r
        self.g = g
        self.b = b
    }

    func mix(_ other: TreeTint, _ t: Double) -> TreeTint {
        TreeTint(r: r + (other.r - r) * t, g: g + (other.g - g) * t, b: b + (other.b - b) * t)
    }

    var color: Color { Color(.sRGB, red: r, green: g, blue: b) }
}
