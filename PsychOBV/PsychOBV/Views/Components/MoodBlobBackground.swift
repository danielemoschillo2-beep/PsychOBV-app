import SwiftUI

/// Le tre derive del design (`@keyframes driftA/B/C`), riportate verbatim.
/// CSS: `from{...} to{...}` con `ease-in-out infinite alternate`.
enum Drift {
    case a, b, c

    /// Stato iniziale (`from`) e finale (`to`): rotazione, scala, traslazione.
    var from: (angle: Double, scale: CGFloat, dx: CGFloat, dy: CGFloat) {
        switch self {
        case .a: (-16, 1.00, 0, 0)
        case .b: (12, 1.00, 0, 0)
        case .c: (-4, 1.02, 0, 0)
        }
    }

    var to: (angle: Double, scale: CGFloat, dx: CGFloat, dy: CGFloat) {
        switch self {
        case .a: (-9, 1.06, 18, -22)
        case .b: (19, 1.08, -24, 16)
        case .c: (4, 0.96, 12, 20)
        }
    }
}

/// Una macchia di colore sfocata (design system — "Sugli sfondi, il colore è una macchia
/// sfocata di grandi dimensioni in movimento lento"). Posizioni e misure replicano verbatim
/// il CSS del design: sono **ellissi** (`border-radius:50%` su un div rettangolare), non cerchi.
struct MoodBlob {
    enum H { case leading(CGFloat), trailing(CGFloat) }
    enum V { case top(CGFloat), bottom(CGFloat) }

    let h: H
    let v: V
    let width: CGFloat
    let height: CGFloat
    let color: Color
    let blur: CGFloat
    let opacity: Double
    let drift: Drift
    let duration: Double

    func centerX(in totalWidth: CGFloat) -> CGFloat {
        switch h {
        case .leading(let x): x + width / 2
        case .trailing(let x): totalWidth - x - width / 2
        }
    }

    func centerY(in totalHeight: CGFloat) -> CGFloat {
        switch v {
        case .top(let y): y + height / 2
        case .bottom(let y): totalHeight - y - height / 2
        }
    }
}

private struct BlobView: View {
    let blob: MoodBlob
    let containerSize: CGSize
    let blendMode: BlendMode
    let bloom: CGFloat
    @State private var drifted = false
    /// Il pensiero del momento che spunta (`Sprout`, issue #35): 0 appena nato, 1 al suo posto.
    /// Tutte le altre macchie stanno a 1.
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.sprout) private var sprout
    @Environment(\.sproutFade) private var sproutFade

    private var phase: (angle: Double, scale: CGFloat, dx: CGFloat, dy: CGFloat) {
        drifted ? blob.drift.to : blob.drift.from
    }

    /// Al buio le macchie **fanno luce** (`screen`): dove si sovrappongono si sommano.
    /// Tenendo premuto «Fatto» crescono fino a riempire lo schermo, come nel chiaro (7 novembre
    /// 2026, Daniele: il colore dell'umore riempie lo schermo, poi la festa). Fino ad allora al
    /// buio crescevano poco e si spegnevano, per non bruciare lo schermo di bianco (settembre
    /// 2026); ma una luce allargata e spenta è marrone. Ora si accendono un po' mentre crescono:
    /// le luci sono poche e con la coda corta, sommate restano del colore dell'umore.
    private var lightens: Bool { blendMode != .multiply }

    private var opacity: Double {
        // Tenendo premuto «Fatto» i colori si fanno più forti (prototipo approvato, settembre
        // 2026): l'opacità sale verso il pieno, senza arrivarci per non diventare cupa.
        blob.opacity + (1 - blob.opacity) * Double(bloom) * 0.35
    }

    private var growth: CGFloat { MoodBlobBackground.bloomGrowth }

    /// Mentre spunta, la macchia parte dal 55% e si avvicina al centro dello schermo, come faceva
    /// prima il livello intero del pensiero.
    private var sproutScale: CGFloat { reduceMotion ? 1 : 0.55 + 0.45 * sprout }

    /// La sua sfocatura, rimpicciolita con lei, più quella di chi sta ancora nascendo (fino a 50).
    private var blurRadius: CGFloat {
        guard sprout < 1 else { return ownBlur }
        let own = ownBlur * sproutScale
        let extra = CGFloat(1 - sprout) * 50
        return (own * own + extra * extra).squareRoot()
    }

    /// Al buio la macchia è una luce (7 novembre 2026, lo scuro definitivo): piena al centro,
    /// spenta prima del bordo, così intorno resta il nero vero. Nel chiaro è un'ellisse piena,
    /// come nel design.
    private var fill: AnyShapeStyle {
        guard lightens else { return AnyShapeStyle(blob.color) }
        return AnyShapeStyle(MoodLight.gradient(blob.color))
    }

    /// Una luce ha già i bordi morbidi: le basta poca sfocatura in più.
    private var ownBlur: CGFloat { lightens ? blob.blur * 0.5 : blob.blur }

    var body: some View {
        Ellipse()
            .fill(fill)
            .frame(width: blob.width, height: blob.height)
            .rotationEffect(.degrees(phase.angle))
            .scaleEffect(phase.scale)
            // Separato dalla deriva: la deriva ha la sua animazione infinita, la fioritura no.
            .scaleEffect(1 + bloom * growth)
            .offset(x: phase.dx, y: phase.dy)
            .position(x: blob.centerX(in: containerSize.width), y: blob.centerY(in: containerSize.height))
            // Dopo `position` la macchia occupa tutto lo schermo: così cresce dal suo centro.
            .scaleEffect(sproutScale)
            .blur(radius: blurRadius)
            .opacity(opacity * sprout * sproutFade)
            // Fusione per singola macchia, non di gruppo: dove si sovrappongono il colore si somma,
            // com'è in CSS con `mix-blend-mode` su ogni div. Anche mentre un pensiero spunta: così
            // a fine animazione non cambia niente di colpo (issue #35).
            .blendMode(blendMode)
            .onAppear {
                // Con «Riduci movimento» le macchie stanno ferme.
                guard !reduceMotion else { return }
                withAnimation(.easeInOut(duration: blob.duration).repeatForever(autoreverses: true)) {
                    drifted = true
                }
            }
    }
}

/// Una luce dell'umore, al buio (7 novembre 2026, lo scuro definitivo): piena al centro, spenta
/// prima del bordo dell'ellisse, così intorno resta il nero vero. La stessa per le macchie
/// (`BlobView`) e per il cursore (`MoodSliderView`).
enum MoodLight {
    static func gradient(_ color: Color) -> EllipticalGradient {
        EllipticalGradient(
            stops: [
                // Centro pieno e coda corta: dove una luce è debole il giallo diventa marrone,
                // quindi la parte debole dev'essere stretta.
                .init(color: color, location: 0),
                .init(color: color.opacity(0.95), location: 0.3),
                .init(color: color.opacity(0.6), location: 0.55),
                .init(color: color.opacity(0.2), location: 0.75),
                .init(color: color.opacity(0), location: 0.92),
            ],
            center: .center, startRadiusFraction: 0, endRadiusFraction: 0.5
        )
    }
}

/// Il velo dietro il testo (12 novembre 2026, chiesto da Daniele: «il colore può andare anche
/// dietro le scritte, con una fascia che tenga sempre visibile il testo, come una sfumatura»).
/// È una fascia del colore del fondo, sfumata in alto e in basso, sopra le macchie e sotto le
/// scritte: nero al buio, il chiaro del fondo nel chiaro. È un livello suo: non tocca il modo in
/// cui ogni macchia si fonde col fondo (issue #35).
///
/// Quanto è forte lo dice l'umore, e i numeri vengono dal conto del contrasto sulle foto, non
/// dall'occhio. **Al buio** serve davvero: bianco su oro pieno fa 1,7 a 1, e l'oro e il vetro di
/// mare sono i più luminosi. **Nel chiaro** il testo scuro si leggeva già (mai sotto 6,8 a 1 su
/// 92 foto): lì il velo è leggero, serve alle righe piccole e grigie sopra le macchie più cariche.
struct TextScrim: View {
    let screen: BlobComposer.Screen
    let mood: MoodColor?
    let dark: Bool
    /// 0…1 mentre si tiene premuto «Fatto»: il velo si apre un po', e il colore riempie lo schermo.
    var bloom: CGFloat = 0

    static func strength(for mood: MoodColor?, dark: Bool) -> Double {
        switch (mood, dark) {
        case (.leggero, true), (.nonSaprei, true), (nil, true): 0.66
        case (.pesante, true): 0.50
        case (.pieno, true): 0.46
        case (.pesante, false), (.pieno, false): 0.26
        case (_, false): 0.16
        }
    }

    var body: some View {
        let strength = Self.strength(for: mood, dark: dark) * Double(1 - 0.45 * bloom)
        let veil = dark ? Color.black : AppColors.background
        LinearGradient(
            stops: screen.scrim.map { .init(color: veil.opacity(strength * Double($0.strength)), location: $0.at) },
            startPoint: .top, endPoint: .bottom
        )
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }
}

/// Sfondo a macchie per una schermata piena (onboarding 2c/2d, home).
/// `multiply` sul chiaro scava nel fondo, `screen` sullo scuro lo illumina (design system).
struct MoodBlobBackground: View {
    var blobs: [MoodBlob] = []
    /// Macchie in frazioni di schermo, generate da `BlobComposer`: si risolvono in punti
    /// solo qui, quando si conosce la misura vera dello schermo.
    var relative: [RelativeBlob] = []
    let blendMode: BlendMode
    /// 0…1: quanto le macchie si allargano (Home, mentre si tiene premuto «Fatto»).
    var bloom: CGFloat = 0

    /// A fioritura piena ogni macchia è grande `1 + bloomGrowth` volte: abbastanza da coprire lo schermo.
    static let bloomGrowth: CGFloat = 2.2

    var body: some View {
        GeometryReader { geo in
            let all = blobs + relative.map { $0.resolved(in: geo.size) }
            ZStack {
                ForEach(all.indices, id: \.self) { i in
                    BlobView(blob: all[i], containerSize: geo.size, blendMode: blendMode, bloom: bloom)
                }
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }
}

extension MoodBlobBackground {
    /// Configurazione verbatim dalle coordinate CSS del design (schermata 2c, riquadro chiaro):
    /// posizioni, misure, sfocature e trasparenze. Le tinte invece sono quelle di `MoodPalette`
    /// (13 ottobre 2026), scelte per somiglianza con quelle del design: il tono pieno dove il
    /// design ne aveva uno pieno, la macchia chiara dove era chiara.
    /// Il file di design non include le macchie per la variante scura di questa schermata
    /// (i contenitori `sc-if` sono vuoti): al buio restano posizioni e misure, e tinte e
    /// trasparenze sono quelle scure di `MoodPalette` (issue #28).
    static func forOnboardingMood(_ mood: OnboardingMoodOption, dark: Bool) -> MoodBlobBackground {
        let f = MoodPalette.family(mood.moodColor, dark: false)
        let lightBlobs: [MoodBlob]

        switch mood {
        case .light:
            lightBlobs = [
                MoodBlob(h: .leading(-90), v: .top(80), width: 420, height: 260,
                         color: Color(hex: f.blobs[0]), blur: 58, opacity: 0.85, drift: .a, duration: 26),
                MoodBlob(h: .trailing(-110), v: .top(380), width: 400, height: 240,
                         color: Color(hex: f.tones[1]), blur: 62, opacity: 0.6, drift: .b, duration: 32),
                MoodBlob(h: .leading(20), v: .bottom(-60), width: 340, height: 220,
                         color: Color(hex: f.blobs[1]), blur: 58, opacity: 0.8, drift: .c, duration: 28),
            ]
        case .neutral:
            lightBlobs = [
                MoodBlob(h: .leading(-90), v: .top(140), width: 420, height: 250,
                         color: Color(hex: f.blobs[0]), blur: 58, opacity: 0.95, drift: .a, duration: 30),
                MoodBlob(h: .trailing(-110), v: .top(430), width: 400, height: 230,
                         color: Color(hex: f.blobs[2]), blur: 62, opacity: 0.8, drift: .b, duration: 34),
            ]
        case .tense:
            lightBlobs = [
                MoodBlob(h: .leading(-70), v: .top(150), width: 360, height: 200,
                         color: Color(hex: f.tones[0]), blur: 54, opacity: 0.72, drift: .a, duration: 22),
                MoodBlob(h: .trailing(-80), v: .top(300), width: 340, height: 190,
                         color: Color(hex: f.tones[2]), blur: 50, opacity: 0.85, drift: .b, duration: 26),
                MoodBlob(h: .leading(40), v: .top(460), width: 300, height: 180,
                         color: Color(hex: f.tones[1]), blur: 52, opacity: 0.55, drift: .c, duration: 24),
                MoodBlob(h: .trailing(10), v: .bottom(-40), width: 280, height: 180,
                         color: Color(hex: f.blobs[0]), blur: 48, opacity: 0.7, drift: .a, duration: 30),
            ]
        case .heavy:
            lightBlobs = [
                MoodBlob(h: .leading(-80), v: .top(380), width: 400, height: 240,
                         color: Color(hex: f.tones[0]), blur: 60, opacity: 0.72, drift: .b, duration: 34),
                MoodBlob(h: .trailing(-100), v: .bottom(-70), width: 400, height: 260,
                         color: Color(hex: f.blobs[0]), blur: 62, opacity: 0.9, drift: .a, duration: 30),
                MoodBlob(h: .leading(30), v: .bottom(60), width: 320, height: 200,
                         color: Color(hex: f.tones[1]), blur: 58, opacity: 0.5, drift: .c, duration: 32),
            ]
        }

        guard dark else {
            return MoodBlobBackground(blobs: lightBlobs, blendMode: .multiply)
        }

        // Al buio: stesse posizioni, tinte della famiglia scura dell'umore (issue #28).
        let darkBlobs = lightBlobs.enumerated().map { i, blob in
            MoodPalette.darkened(blob, mood: mood.moodColor, index: i)
        }
        return MoodBlobBackground(blobs: darkBlobs, blendMode: .screen)
    }
}

extension MoodBlob {
    /// L'unica macchia di impostazioni e blocco, in basso a sinistra: il vetro di mare di «non
    /// saprei», come le schermate dove l'umore non si sa (scelto da Daniele il 13 ottobre 2026).
    /// Al buio è bassa: sono schermate di servizio, il colore non racconta niente.
    static func settingsBlob(dark: Bool) -> MoodBlob {
        let blob = MoodBlob(h: .leading(-70), v: .bottom(-100), width: 340, height: 220,
                            color: Color(hex: MoodPalette.family(.nonSaprei, dark: false).blobs[0]),
                            blur: 58, opacity: 0.5, drift: .a, duration: 34)
        return dark ? MoodPalette.darkened(blob, mood: .nonSaprei, index: 0, strength: 0.5) : blob
    }
}
