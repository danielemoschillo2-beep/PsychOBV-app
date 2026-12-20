import SwiftUI

/// La settimana in corso, da lunedì a domenica (issue #39).
struct WeekStrip: Equatable {
    enum Day: Equatable {
        /// Obiettivo fatto: il colore di quel mattino.
        case done(MoodColor)
        /// Pausa, giornata piena, giorno libero: la serie passa.
        case rest
        /// Giorno saltato tenuto con lo scudo: la serie passa anche lui.
        case shielded
        /// Saltato senza scudo, oppure non ancora arrivato: niente.
        case none
    }

    var days: [Day]
    /// 0 = lunedì … 6 = domenica.
    var todayIndex: Int

    static let empty = WeekStrip(days: Array(repeating: .none, count: 7), todayIndex: 0)

    /// I giorni fatti fino a oggi compreso.
    var doneCount: Int {
        days.prefix(todayIndex + 1).filter { if case .done = $0 { true } else { false } }.count
    }
}

/// La riga della settimana unita, come Duolingo (scelta da Daniele il 13 ottobre, la «A»): le
/// lettere sopra, un cerchio per giorno, e i giorni della serie legati da una fascia che sfuma da un
/// colore all'altro.
/// - Giorno fatto: cerchio pieno del colore di quel mattino.
/// - Pausa, giornata piena, giorno libero, scudo: la fascia passa schiarita, con un anellino vuoto.
/// - Giorno saltato senza scudo: nessun segno, e la fascia si spezza.
/// - Oggi, prima di «Fatto»: anello marcato; quando si fa, il cerchio si riempie e la fascia lo
///   raggiunge (`today`), poi un alone. I giorni che vengono: anello appena accennato.
/// Niente X, niente rosso, niente «4 su 7». Misure del disegno (`gen9.joined_row`): 300×56.
/// In Home, nella pillola, è piccola e senza lettere (`letters: false`), e mentre si tiene premuto
/// «Fatto» il cerchio di oggi si riempie e la fascia lo raggiunge: per questo `today` si anima.
struct WeekRow: View, Animatable {
    let week: WeekStrip
    /// Oggi, se è fatto: 0 ancora da fare, 1 pieno con la fascia arrivata. In mezzo si riempie.
    var today: Double = 1
    var letters = true

    var animatableData: Double {
        get { today }
        set { today = newValue }
    }

    @Environment(\.colorScheme) private var scheme

    private static let names = ["L", "M", "M", "G", "V", "S", "D"]
    private var size: CGSize { CGSize(width: 300, height: letters ? 56 : 30) }

    var body: some View {
        Canvas { context, canvas in
            context.scaleBy(x: canvas.width / size.width, y: canvas.width / size.width)
            draw(in: &context, dark: scheme == .dark)
        }
        .aspectRatio(size.width / size.height, contentMode: .fit)
        .accessibilityHidden(true)
    }

    /// Che cosa c'è da disegnare in un giorno.
    private enum Mark {
        case done(MoodColor)
        case kept
        case skipped
        case today(MoodColor?)
        case future
    }

    private func mark(_ i: Int) -> Mark {
        let day = week.days.indices.contains(i) ? week.days[i] : .none
        if i > week.todayIndex { return .future }
        if i == week.todayIndex {
            switch day {
            case .done(let mood): return .today(mood)
            case .rest, .shielded: return .kept
            case .none: return .today(nil)
            }
        }
        switch day {
        case .done(let mood): return .done(mood)
        case .rest, .shielded: return .kept
        case .none: return .skipped
        }
    }

    private static func easeOut(_ x: Double) -> Double { 1 - pow(1 - x, 3) }
    private static func easeInOut(_ x: Double) -> Double { x < 0.5 ? 4 * x * x * x : 1 - pow(-2 * x + 2, 3) / 2 }
    /// Arriva un filo oltre e torna: il cerchio che si riempie sembra elastico.
    private static func easeOutBack(_ x: Double) -> Double {
        let c = 1.2
        return 1 + (c + 1) * pow(x - 1, 3) + c * pow(x - 1, 2)
    }

    private func draw(in context: inout GraphicsContext, dark: Bool) {
        let step = (size.width - 60) / 6, x0: CGFloat = 30, cy: CGFloat = letters ? 36 : 15, r: CGFloat = 11.5
        // Piccola, i contorni sottili sparirebbero: si ingrossano.
        let line: CGFloat = letters ? 1 : 1.8
        let marks = (0..<7).map { mark($0) }
        let fillToday = min(max(today, 0), 1)
        // Oggi che si fa, in tre tempi che si sovrappongono: la fascia scivola fino a oggi, il
        // cerchio si riempie dal centro (con un filo di rimbalzo), poi l'alone si allarga.
        let band = Self.easeInOut(min(fillToday / 0.55, 1))
        let grow = Self.easeOutBack(min(max((fillToday - 0.3) / 0.45, 0), 1))
        let glow = Self.easeOut(min(max((fillToday - 0.6) / 0.4, 0), 1))
        func inSeries(_ i: Int) -> Bool {
            switch marks[i] {
            case .done, .kept: true
            case .today(let mood): mood != nil && fillToday > 0
            default: false
            }
        }
        func fill(_ mood: MoodColor) -> TreeTint {
            let family = MoodPalette.family(mood, dark: dark)
            return TreeTint(family.dot).mix(TreeTint(family.tones[0]), 0.2)
        }
        let background = TreeTint(dark ? AppColors.Dark.background : AppColors.Light.backgroundAlt)
        func pale(_ t: TreeTint) -> TreeTint { t.mix(background, dark ? 0.55 : 0.62) }
        func tone(_ i: Int) -> TreeTint {
            switch marks[i] {
            case .done(let mood), .today(.some(let mood)): return fill(mood)
            default:
                // Dentro la serie ma vuoto: il colore del giorno fatto accanto, schiarito.
                for j in [i - 1, i + 1] where (0..<7).contains(j) && inSeries(j) {
                    switch marks[j] {
                    case .done(let mood), .today(.some(let mood)): return pale(fill(mood))
                    default: continue
                    }
                }
                return pale(TreeTint(dark ? AppColors.Dark.rest : AppColors.Light.rest))
            }
        }
        let ink = TreeTint(dark ? AppColors.Dark.ink : AppColors.Light.ink)
        func inkOpacity(_ a: Double) -> Double { dark ? min(a + 0.14, 0.96) : a }

        // La fascia, fra due giorni vicini della serie. Verso oggi cresce mentre si fa.
        for i in 0..<6 where inSeries(i) && inSeries(i + 1) {
            let xa = x0 + CGFloat(i) * step, xb = x0 + CGFloat(i + 1) * step
            var reach: CGFloat = 1
            if case .today = marks[i + 1] { reach = CGFloat(band) }
            let rect = CGRect(x: xa, y: cy - r, width: (xb - xa) * reach, height: 2 * r)
            context.fill(Path(rect), with: .linearGradient(
                Gradient(colors: [tone(i).color, tone(i + 1).color]),
                startPoint: CGPoint(x: xa, y: 0), endPoint: CGPoint(x: xb, y: 0)))
        }

        for i in 0..<7 {
            let x = x0 + CGFloat(i) * step
            let circle = CGRect(x: x - r, y: cy - r, width: 2 * r, height: 2 * r)
            var letterOpacity = 0.52
            var isToday = false
            switch marks[i] {
            case .done:
                context.fill(Path(ellipseIn: circle), with: .color(tone(i).color))
            case .kept:
                context.fill(Path(ellipseIn: circle), with: .color(tone(i).color))
                let ring = TreeTint(dark ? AppColors.Dark.rest : AppColors.Light.rest).mix(ink, 0.15)
                context.stroke(Path(ellipseIn: circle.insetBy(dx: 4.6, dy: 4.6)),
                               with: .color(ring.color.opacity(0.8)), lineWidth: 1.4 * line)
                isToday = i == week.todayIndex
            case .skipped:
                break
            case .today(let mood):
                isToday = true
                let empty = 1 - (mood == nil ? 0 : min(max((fillToday - 0.25) / 0.35, 0), 1))
                if empty > 0 {
                    context.stroke(Path(ellipseIn: circle.insetBy(dx: 0.7, dy: 0.7)),
                                   with: .color(ink.color.opacity((dark ? 0.42 : 0.3) * empty)), lineWidth: 1.5 * line)
                }
                if mood != nil, fillToday > 0 {
                    // L'alone, poi il cerchio che si riempie dal centro.
                    if glow > 0, case .today(.some(let m)) = marks[i] {
                        let halo = Color(hex: MoodPalette.family(m, dark: dark).tones[0])
                        let hr = 12 + (letters ? 10 : 3) * CGFloat(glow)
                        context.fill(Path(ellipseIn: CGRect(x: x - hr, y: cy - hr, width: hr * 2, height: hr * 2)),
                                     with: .radialGradient(Gradient(colors: [halo.opacity(0.5 * glow), halo.opacity(0)]),
                                                           center: CGPoint(x: x, y: cy), startRadius: 0, endRadius: hr))
                    }
                    let k = CGFloat(grow)
                    if k > 0 {
                        let rr = r * k
                        context.fill(Path(ellipseIn: CGRect(x: x - rr, y: cy - rr, width: rr * 2, height: rr * 2)),
                                     with: .color(tone(i).color))
                    }
                }
            case .future:
                letterOpacity = 0.24
                context.stroke(Path(ellipseIn: circle.insetBy(dx: 0.7, dy: 0.7)),
                               with: .color(ink.color.opacity(dark ? 0.2 : 0.12)), lineWidth: 1.2 * line)
            }
            if isToday { letterOpacity = 0.85 }
            guard letters else { continue }
            let letter = Text(Self.names[i])
                .font(.system(size: 10.5, weight: isToday ? .semibold : .medium))
                .tracking(0.5)
                .foregroundStyle(ink.color.opacity(inkOpacity(letterOpacity)))
            context.draw(letter, at: CGPoint(x: x, y: 8.5), anchor: .center)
        }
    }
}
