import SwiftUI

/// Il cursore dell'umore. Lo stesso in quattro punti dell'app: il check-in del mattino (3b),
/// la riflessione della sera (al posto delle quattro carte di 4b), l'onboarding (2c) e i
/// pensieri del momento.
///
/// Niente oggetti in mezzo e niente che si sposta: è tutto lo schermo a cambiare colore.
/// Si scorre a sinistra o a destra **in qualunque punto**; al centro il colore è tenue,
/// verso gli estremi si accende (blu quando pesa, giallo quando va bene). Sotto, una fila
/// di tacche segue il dito, e ogni tacca è un «tic» leggero sul telefono. Nessun numero.
///
/// Solo la linea pesante ↔ bene. «Piena, troppo» non si sceglie più qui (1 ottobre 2026,
/// issue #9): la tensione arriva dalle parole. I giorni registrati prima con «Piena»
/// restano com'erano.
///
/// Dal 5 ottobre 2026 (scelte di Daniele, algoritmo.md sezione 17): le scritte piccole sono
/// più scure e hanno dietro un velo leggero del colore di fondo (`MoodVeil`), così si leggono
/// anche sui colori forti; all'apertura un'onda leggera passa una volta sulle tacche, da
/// sinistra a destra, per dire «qui si scorre» senza parole.
///
/// Schermata **non presente nel design consegnato**: copy e misure sono di test,
/// ricavate dal prototipo approvato (scorri ovunque + tacche).
struct MoodSliderView: View {
    /// Quello che sta sopra al titolo.
    enum Header {
        /// La barra di avanzamento del check-in del mattino (3b).
        case checkInProgress
        /// «SONO LE 21:40»: la sera e i pensieri del momento.
        case time
        /// Passo dell'onboarding: numero del passo e totale.
        case onboarding(step: Int, total: Int)
    }

    var header: Header = .checkInProgress
    var title: String = "E adesso, come ti senti?"
    var subtitle: String = "Scorri a sinistra o a destra, in qualunque punto."
    @Binding var value: Double
    @Binding var hasMoved: Bool
    var primaryTitle: String = "Avanti"
    /// Via d'uscita sotto il pulsante. `nil` = nessuna (onboarding).
    var secondaryTitle: String? = "Salta"
    let onContinue: () -> Void
    var onSkip: () -> Void = {}
    /// Solo onboarding: la freccia «←» verso il passo prima (issue #36). Qui niente
    /// trascinamento dal bordo: col cursore lo stesso dito sposterebbe anche il colore.
    var onBack: (() -> Void)? = nil

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Il valore da cui è partito il trascinamento in corso: lo scorrimento è relativo,
    /// conta quanto si sposta il dito, non dove appoggia.
    @State private var dragStartValue: Double?
    /// «Avanti» toccato: le macchie si ammorbidiscono sul posto prima di passare oltre.
    @State private var isLeaving = false
    @State private var smoother = MoodSmoother()
    @State private var feedback = MoodTickFeedback()
    /// Dove stanno le scritte piccole sullo schermo: il velo si mette dietro di loro.
    @State private var marks = MoodVeil.Marks()
    /// Quando si è aperta la schermata: l'onda sulle tacche parte da qui.
    @State private var openedAt: Date?

    private var dark: Bool { colorScheme == .dark }
    private var band: MoodScale.Band { MoodScale.band(for: value) }

    var body: some View {
        ZStack {
            AppColors.backgroundAlt.ignoresSafeArea()

            MoodField(value: value, active: hasMoved, leaving: isLeaving, dark: dark,
                      animated: !reduceMotion, smoother: smoother)
                .ignoresSafeArea()

            MoodVeil(marks: marks, dark: dark)
                .opacity(isLeaving || marks.railTop == 0 ? 0 : 1)
                .ignoresSafeArea()

            dragSurface
                .ignoresSafeArea()

            content
        }
        .onAppear { openedAt = .now }
    }

    /// Le scritte piccole: inchiostro più scuro, che col velo dietro arriva a 4,5:1.
    private static let readableInk = 0.72

    // MARK: - Contenuto

    private var content: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Fuori dal blocco qui sotto, che non riceve i tocchi: nell'onboarding c'è la freccia
            // «←». La barra dentro non ferma il dito.
            headerView
                .padding(.top, 16)

            VStack(alignment: .leading, spacing: 0) {
                Text(title)
                    .font(.app(37, weight: .medium, relativeTo: .title))
                    .tracking(-1.4)
                    .foregroundStyle(AppColors.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 22)

                Text(subtitle)
                    .font(.app(16.5, relativeTo: .subheadline))
                    .foregroundStyle(AppColors.secondaryText(Self.readableInk))
                    .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).maxY } action: { marks.subtitleBottom = $0 }
                    .padding(.top, 10)

                Spacer(minLength: 16)

                Text(hasMoved ? band.title : " ")
                    .font(.app(44, weight: .medium, relativeTo: .largeTitle))
                    .fixedSize(horizontal: false, vertical: true)
                    .tracking(-1.6)
                    .foregroundStyle(AppColors.ink)
                    .contentTransition(.opacity)
                    .animation(.easeInOut(duration: 0.2), value: band)

                Spacer(minLength: 16)

                // `active` deve essere lo stesso che riceve `MoodField`: le due viste fanno
                // avanzare lo stesso inseguitore, e valori diversi si annullerebbero a vicenda.
                MoodTickRail(value: value, active: hasMoved, showsSelection: hasMoved,
                             leaving: isLeaving, animated: !reduceMotion, smoother: smoother, feedback: feedback,
                             openedAt: openedAt)
                    .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).minY } action: { marks.railTop = $0 }

                HStack {
                    Text("pesante")
                    Spacer()
                    Text("bene")
                }
                .font(.app(13))
                .foregroundStyle(AppColors.secondaryText(Self.readableInk))
                .padding(.top, 10)
                .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).maxY } action: { marks.labelsBottom = $0 }
                .padding(.bottom, 26)
            }
            // Le scritte non fermano il dito: si può scorrere anche sopra il titolo.
            .allowsHitTesting(false)
            .accessibilityHidden(true)

            VStack(spacing: 4) {
                PrimaryButton(title: primaryTitle, isOn: hasMoved, action: continueTapped)
                    .disabled(!hasMoved || isLeaving)
                if let secondaryTitle {
                    SecondaryTextButton(title: secondaryTitle, ink: Self.readableInk, action: onSkip)
                        .disabled(isLeaving)
                        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).minY } action: { marks.skipTop = $0 }
                }
            }
        }
        .opacity(isLeaving ? 0 : 1)
        .padding(.horizontal, AppSpacing.screenHorizontal)
        .padding(.bottom, 40)
    }

    @ViewBuilder
    private var headerView: some View {
        switch header {
        case .checkInProgress:
            progressBar
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        case .time:
            EveningTimeLabel()
                .frame(maxWidth: .infinity, alignment: .leading)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        case .onboarding(let step, let total):
            // Mentre il cursore esce verso il passo dopo, la freccia non torna più indietro.
            OnboardingHeader(step: step, total: total, onBack: onBack)
                .disabled(isLeaving)
        }
    }

    /// Tutto lo schermo, sotto le scritte: qui parte il trascinamento. I pulsanti stanno
    /// sopra e restano pulsanti, quindi un dito che parte da «Avanti» non sposta il colore.
    private var dragSurface: some View {
        GeometryReader { geo in
            Color.clear
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { drag in
                            guard !isLeaving else { return }
                            if dragStartValue == nil {
                                dragStartValue = value
                                smoother.gliding = false
                                feedback.arm()
                            }
                            let travel = max(geo.size.width * 0.75, 1)
                            let moved = Double(drag.translation.width / travel)
                            let raw = (dragStartValue ?? value) + moved
                            value = min(max(raw, 0), 1)
                            if abs(drag.translation.width) > 4 { hasMoved = true }
                        }
                        .onEnded { drag in
                            defer { dragStartValue = nil }
                            guard !isLeaving, let start = dragStartValue else { return }
                            // Lancio: il cursore prosegue nella direzione del dito e rallenta da
                            // solo (la scivolata la fa `MoodSmoother`). Se il dito si ferma prima
                            // di alzarsi, la proiezione coincide con dove sta e non scivola.
                            let travel = max(geo.size.width * 0.75, 1)
                            let extra = (drag.predictedEndTranslation.width - drag.translation.width) * Self.momentum
                            value = min(max(start + Double((drag.translation.width + extra) / travel), 0), 1)
                            smoother.gliding = true
                        }
                )
        }
        .accessibilityElement()
        .accessibilityLabel("Come ti senti")
        .accessibilityValue(hasMoved ? band.title : "Non scelto")
        .accessibilityHint("Scorri in alto o in basso con un dito per cambiare")
        .accessibilityAdjustableAction { direction in
            let step = 0.2
            switch direction {
            case .increment:
                value = min(value + step, 1)
            case .decrement:
                value = max(value - step, 0)
            @unknown default: break
            }
            hasMoved = true
        }
    }

    /// Quanta parte della spinta del lancio diventa scivolata (1 = quella proposta da iOS).
    private static let momentum: CGFloat = 0.5

    private func continueTapped() {
        guard !isLeaving else { return }
        Haptics.soft()
        withAnimation(.easeInOut(duration: 0.6)) { isLeaving = true }
        Task {
            try? await Task.sleep(for: .milliseconds(reduceMotion ? 0 : 450))
            onContinue()
        }
    }

    /// Dal racconto (metà) a tre quarti.
    private var progressBar: some View {
        ProgressLine(progress: 0.75, from: 0.5)
    }
}

// MARK: - Movimento

/// La posizione **a schermo** di tacche e colore, che insegue quella vera del dito.
///
/// - Col dito appoggiato insegue quasi subito: ogni fotogramma copre il 40% della distanza
///   (a 60 fps), un ritardo appena percettibile che toglie la rigidità.
/// - Dopo un lancio (`gliding`) scivola più piano, il 10% a fotogramma, e si ferma da sola:
///   è la scivolata che c'era prima e che sul telefono mancava.
///
/// Le vibrazioni seguono questa posizione, non il dito: il tic arriva quando la tacca
/// a schermo si sposta, anche durante la scivolata.
/// È una classe non osservata di proposito: aggiornarla non ridisegna nulla da sola,
/// ci pensa `TimelineView`. Due viste la leggono nello stesso fotogramma: il secondo
/// passo con la stessa data non cambia niente.
final class MoodSmoother {
    private(set) var value = 0.5
    private(set) var active = 0.0
    private(set) var leaving = 0.0
    /// `true` dopo un lancio, fino al prossimo tocco.
    var gliding = false
    private var lastDate: Date?

    func step(value target: Double, active: Bool, leaving: Bool, at date: Date) {
        let frames = min(max(date.timeIntervalSince(lastDate ?? date), 0), 0.1) * 60
        lastDate = date
        value += (target - value) * (1 - pow(gliding ? 0.90 : 0.60, frames))
        self.active += ((active ? 1 : 0) - self.active) * (1 - pow(0.75, frames))
        self.leaving += ((leaving ? 1 : 0) - self.leaving) * (1 - pow(0.96, frames))
    }

    /// Movimento ridotto: niente inseguimento, i valori sono subito quelli veri.
    func snap(value target: Double, active: Bool, leaving: Bool) {
        value = target
        self.active = active ? 1 : 0
        self.leaving = leaving ? 1 : 0
        lastDate = nil
    }
}

// MARK: - Colore

/// I toni delle macchie, presi da `MoodPalette` (13 ottobre 2026). Quattro per famiglia,
/// perché le macchie vicine non abbiano mai esattamente lo stesso colore.
enum MoodTint {
    typealias RGB = (r: Double, g: Double, b: Double)

    /// Al centro e prima di scegliere: le macchie chiare di «né su né giù», il vetro di mare.
    static let neutral = blobs(.nonSaprei, dark: false)
    /// Verso «pesante», accesi.
    static let heavy = vivid(.pesante, dark: false)
    /// Verso «bene», accesi.
    static let light = vivid(.leggero, dark: false)

    /// Al buio (issue #28): le stesse famiglie nelle tinte scure di `MoodPalette`,
    /// non i pastelli del chiaro abbassati, che sul nero diventavano tutti la stessa nebbia.
    enum Dark {
        static let neutral = blobs(.nonSaprei, dark: true)
        static let heavy = vivid(.pesante, dark: true)
        static let light = vivid(.leggero, dark: true)
    }

    private static func blobs(_ mood: MoodColor, dark: Bool) -> [RGB] {
        MoodPalette.family(mood, dark: dark).blobs.prefix(4).map { rgb($0) }
    }

    /// Il punto pieno della famiglia alternato ai due toni più carichi.
    private static func vivid(_ mood: MoodColor, dark: Bool) -> [RGB] {
        let f = MoodPalette.family(mood, dark: dark)
        return [f.dot, f.tones[1], f.dot, f.tones[0]].map { rgb($0) }
    }

    private static func rgb(_ hex: String) -> RGB {
        var value: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&value)
        return (Double((value >> 16) & 0xFF), Double((value >> 8) & 0xFF), Double(value & 0xFF))
    }

    static func mix(_ a: RGB, _ b: RGB, _ t: Double) -> RGB {
        (a.r + (b.r - a.r) * t, a.g + (b.g - a.g) * t, a.b + (b.b - a.b) * t)
    }

    static func color(_ c: RGB, opacity: Double = 1) -> Color {
        Color(.sRGB, red: c.r / 255, green: c.g / 255, blue: c.b / 255, opacity: opacity)
    }
}

// MARK: - Macchie

/// Cinque macchie sparse su tutto lo schermo, sempre negli stessi posti: a cambiare è il
/// colore, non la posizione. Derivano appena, per restare vive.
private struct MoodField: View {
    let value: Double
    let active: Bool
    let leaving: Bool
    let dark: Bool
    let animated: Bool
    let smoother: MoodSmoother

    /// x e y in frazione dello schermo (angolo in alto a sinistra della macchia),
    /// larghezza e altezza in punti su uno schermo largo 360.
    private static let spots: [(x: CGFloat, y: CGFloat, w: CGFloat, h: CGFloat)] = [
        (-0.30, -0.08, 420, 300), (0.48, 0.18, 380, 280), (-0.20, 0.42, 400, 280),
        (0.50, 0.62, 380, 300), (-0.10, 0.82, 420, 260),
    ]

    var body: some View {
        GeometryReader { geo in
            TimelineView(.animation(paused: !animated)) { timeline in
                let _ = animated
                    ? smoother.step(value: value, active: active, leaving: leaving, at: timeline.date)
                    : smoother.snap(value: value, active: active, leaving: leaving)
                let time = animated ? timeline.date.timeIntervalSinceReferenceDate : 0
                let v = smoother.value
                let intensity = abs(v - 0.5) * 2
                let accent = pow(intensity, 0.8) * smoother.active
                let lineEnds = v < 0.5 ? (dark ? MoodTint.Dark.heavy : MoodTint.heavy)
                                       : (dark ? MoodTint.Dark.light : MoodTint.light)
                let neutralTints = dark ? MoodTint.Dark.neutral : MoodTint.neutral
                // Al buio il colore scelto si accende più di quello di partenza: un pastello
                // acceso sul nero è grigio, un giallo spento è marrone. Dal 7 novembre 2026 al
                // buio le macchie sono luci (come nella Home): centro pieno e coda corta sul
                // nero vero, quindi possono essere più forti senza velare tutto lo schermo.
                let darkStrength = 0.55 + 0.4 * accent
                let unit = geo.size.width / 360
                let leave = smoother.leaving

                ZStack {
                    ForEach(Self.spots.indices, id: \.self) { i in
                        let spot = Self.spots[i]
                        let w = spot.w * unit, h = spot.h * unit
                        let phase = Double(i)
                        let tint = MoodTint.mix(neutralTints[i % 4], lineEnds[i % 4], accent)
                        let baseOpacity = 0.4 + (0.15 + 0.40 * intensity) * smoother.active

                        Ellipse()
                            .fill(dark ? AnyShapeStyle(MoodLight.gradient(MoodTint.color(tint)))
                                       : AnyShapeStyle(MoodTint.color(tint)))
                            .frame(width: w, height: h)
                            .rotationEffect(.degrees(sin(time * 0.15 + phase) * 10))
                            .scaleEffect(1 + leave * 0.15)
                            .offset(x: sin(time * 0.22 + phase * 1.7) * 16,
                                    y: cos(time * 0.18 + phase) * 12)
                            .position(x: geo.size.width * spot.x + w / 2,
                                      y: geo.size.height * spot.y + h / 2)
                            .opacity(baseOpacity * (1 - leave * 0.3) * (dark ? darkStrength : 1))
                    }
                }
                // Al buio meno sfocatura: la coda lunga di una luce è la parte debole, e un oro debole è
                // tabacco (7 novembre 2026).
                .blur(radius: (64 - 14 * intensity + leave * 14) * (dark ? 0.35 : 1))
                .blendMode(dark ? .screen : .multiply)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// MARK: - Velo

/// Il velo dietro le scritte piccole (5 ottobre 2026): il colore di fondo, leggero, dietro il
/// sottotitolo in alto e dietro «pesante», «bene» e «Salta» in basso; in mezzo il colore resta
/// pieno. Con l'inchiostro più scuro le scritte arrivano a 4,5:1 su tutti i colori: i valori sono
/// stati misurati sulle foto del cursore ai due estremi, nel chiaro e al buio.
private struct MoodVeil: View {
    /// Le posizioni delle scritte, in coordinate dello schermo.
    struct Marks: Equatable {
        var subtitleBottom: CGFloat = 0
        var railTop: CGFloat = 0
        var labelsBottom: CGFloat = 0
        /// `0` senza «Salta» (onboarding): il velo pieno comincia sotto «pesante» e «bene».
        var skipTop: CGFloat = 0
    }

    let marks: Marks
    let dark: Bool

    /// Quanto velo: in alto, alle scritte sotto le tacche, da «Salta» in giù.
    private var amount: (top: Double, labels: Double, bottom: Double) {
        // Al buio più forte dal 7 novembre 2026: le luci accese sono più chiare delle macchie di
        // prima, e «bene» sul blu pieno scendeva a 1,9:1. Rimisurato ai due estremi.
        dark ? (0.55, 0.74, 0.74) : (0.42, 0.54, 0.60)
    }

    /// Quanto è lunga la sfumatura, in punti.
    private static let fade: CGFloat = 70

    var body: some View {
        GeometryReader { geo in
            let origin = geo.frame(in: .global).minY
            let height = max(geo.size.height, 1)
            let a = amount
            let veil = AppColors.backgroundAlt

            // In alto: pieno fino al sottotitolo, poi sfuma.
            let subtitle = marks.subtitleBottom - origin
            let topHeight = min(max(subtitle + Self.fade, 1), height)
            let topStop = min(max(subtitle / topHeight, 0), 1)

            // In basso: da niente sopra le tacche, alle scritte, a «Salta» e fino in fondo.
            let start = min(max(marks.railTop - origin - Self.fade, 0), height - 1)
            let span = height - start
            let railStop = min(max((marks.railTop - origin - start) / span, 0), 1)
            let fullAt = marks.skipTop > 0 ? marks.skipTop : marks.labelsBottom
            let bottomStop = min(max((fullAt - origin - start) / span, railStop), 1)

            ZStack(alignment: .top) {
                LinearGradient(stops: [
                    .init(color: veil.opacity(a.top), location: 0),
                    .init(color: veil.opacity(a.top), location: topStop),
                    .init(color: veil.opacity(0), location: 1),
                ], startPoint: .top, endPoint: .bottom)
                .frame(height: topHeight)

                LinearGradient(stops: [
                    .init(color: veil.opacity(0), location: 0),
                    .init(color: veil.opacity(a.labels), location: railStop),
                    .init(color: veil.opacity(a.bottom), location: bottomStop),
                    .init(color: veil.opacity(a.bottom), location: 1),
                ], startPoint: .top, endPoint: .bottom)
                .frame(height: span)
                .offset(y: start)
            }
            .frame(width: geo.size.width, height: height, alignment: .top)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// MARK: - Tacche

/// La fila di tacche al posto del binario. Quella dove sta il cursore è piena, e le vicine
/// scendono **a gradini** (non a montagna): si vede bene su che tacca si è. Seguono la
/// posizione a schermo di `MoodSmoother`, e ogni tacca che cambia è un «tic» sul telefono.
private struct MoodTickRail: View {
    static let count = 33

    let value: Double
    /// Per l'inseguitore del colore: lo stesso valore che riceve `MoodField`.
    let active: Bool
    /// Per il disegno: prima di scegliere la linea resta bassa.
    let showsSelection: Bool
    let leaving: Bool
    let animated: Bool
    let smoother: MoodSmoother
    let feedback: MoodTickFeedback
    /// Quando si è aperta la schermata, per l'onda dell'invito. `nil` finché non compare.
    let openedAt: Date?

    static func index(for value: Double) -> Int {
        Int((min(max(value, 0), 1) * Double(count - 1)).rounded())
    }

    /// Altezza e inchiostro per distanza in tacche da quella scelta: 0, 1, 2, dalla terza in poi.
    private static let heights: [CGFloat] = [34, 23, 14, 8]
    private static let inks: [Double] = [0.85, 0.55, 0.38, 0.22]

    /// L'invito all'apertura (5 ottobre 2026): dopo un attimo un'onda passa una volta sulle
    /// tacche, da sinistra a destra, e si ferma. Solo prima di scegliere, e mai con «Riduci
    /// movimento». Dal 13 ottobre 2026 (Daniele: «a scalino») non è più una curva morbida: ha i
    /// gradini della scelta, più chiari, e salta di tacca in tacca, come il cursore che si sposta
    /// da solo una volta.
    private static let waveDelay = 0.6
    private static let waveDuration = 1.8
    /// L'inchiostro dei gradini dell'onda: più chiaro di quello della scelta, che resta più forte.
    private static let waveInks: [Double] = [0.5, 0.34, 0.24]

    /// Il gradino dell'onda sulla tacca `k` adesso: 0 in cima, 1 e 2 ai lati; `nil` fuori.
    private func wave(_ k: Int, at date: Date) -> Int? {
        guard animated, !showsSelection, !leaving, let openedAt else { return nil }
        let t = date.timeIntervalSince(openedAt) - Self.waveDelay
        guard t > 0, t < Self.waveDuration else { return nil }
        // La cima entra da fuori a sinistra ed esce da fuori a destra, una tacca alla volta.
        let span = Self.count + 5
        let front = Int((Double(span) * t / Self.waveDuration).rounded(.down)) - 3
        let step = abs(k - front)
        return step < Self.waveInks.count ? step : nil
    }

    var body: some View {
        TimelineView(.animation(paused: !animated)) { timeline in
            let _ = animated
                ? smoother.step(value: value, active: active, leaving: leaving, at: timeline.date)
                : smoother.snap(value: value, active: active, leaving: leaving)
            let current = Self.index(for: smoother.value)
            // Qui e non nel gesto: il tic accompagna la tacca che si muove a schermo.
            let _ = feedback.show(current, enabled: showsSelection && !leaving)

            // Posizioni calcolate: le tacche stanno a distanze uguali, da bordo a bordo.
            GeometryReader { geo in
                ZStack(alignment: .bottomLeading) {
                    ForEach(0..<Self.count, id: \.self) { k in
                        let step = min(abs(k - current), Self.heights.count - 1)
                        let width: CGFloat = showsSelection && step == 0 ? 3 : 2
                        let waveStep = wave(k, at: timeline.date)
                        // Inchiostro, non il colore dell'umore: sullo sfondo acceso le tacche
                        // colorate sparivano. Il colore lo porta già tutto lo schermo.
                        Capsule()
                            .fill(AppColors.ink.opacity(showsSelection ? Self.inks[step]
                                                        : waveStep.map { Self.waveInks[$0] } ?? 0.16))
                            .frame(width: width, height: showsSelection ? Self.heights[step]
                                                        : waveStep.map { Self.heights[$0] } ?? 8)
                            .offset(x: center(k, in: geo.size.width) - width / 2)
                    }
                }
                .frame(width: geo.size.width, height: 34, alignment: .bottomLeading)
            }
            .frame(height: 34)
        }
    }

    /// Dove sta il centro di una tacca: a distanze uguali, dal bordo sinistro al destro.
    private func center(_ k: Int, in width: CGFloat) -> CGFloat {
        1 + CGFloat(Double(k) / Double(Self.count - 1)) * (width - 2)
    }
}

/// Ricorda l'ultima tacca mostrata e decide che colpo dare. Non osservata: non ridisegna nulla.
/// In fondo alla corsa il colpo forte arriva una volta sola; si ricarica tornando indietro.
/// Non vibra finché la persona non ha toccato lo schermo: se il cursore si assesta da solo
/// all'apertura, il telefono resta fermo.
final class MoodTickFeedback {
    private let haptic = SliderHaptic()
    private var lastIndex: Int?
    private var armed = false

    /// Il dito si appoggia: accende il motore e da qui in poi le tacche vibrano.
    func arm() {
        haptic.prepare()
        armed = true
    }

    func show(_ index: Int, enabled: Bool) {
        defer { lastIndex = index }
        guard armed, enabled, let last = lastIndex, index != last else { return }
        if index == 0 || index == MoodTickRail.count - 1 {
            haptic.edge()
        } else {
            haptic.tick(count: abs(index - last))
        }
    }
}

#Preview {
    @Previewable @State var value = 0.5
    @Previewable @State var moved = false
    MoodSliderView(value: $value, hasMoved: $moved, onContinue: {}, onSkip: {})
}
