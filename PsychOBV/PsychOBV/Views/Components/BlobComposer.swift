import SwiftUI

/// Una macchia espressa in **frazioni dello schermo**, non in punti: la stessa composizione
/// si vede uguale su un iPhone piccolo e su un Pro Max. La produce `BlobComposer`.
///
/// `x`/`y` sono il centro (possono uscire dai bordi: −0.1 … 1.1, come nel design, dove le
/// macchie sbordano). `width`/`height` sono frazioni della **larghezza** in entrambi i casi,
/// così le ellissi restano proporzionate e non si stirano sugli schermi lunghi.
struct RelativeBlob {
    var x: CGFloat
    var y: CGFloat
    var width: CGFloat
    var height: CGFloat
    var color: Color
    /// Sfocatura in punti su schermo di riferimento (390 pt di larghezza): viene riscalata.
    var blur: CGFloat
    var opacity: Double
    var drift: Drift
    var duration: Double

    static let referenceWidth: CGFloat = 390

    func resolved(in size: CGSize) -> MoodBlob {
        let scale = size.width / Self.referenceWidth
        let w = width * size.width
        let h = height * size.width
        return MoodBlob(
            h: .leading(x * size.width - w / 2),
            v: .top(y * size.height - h / 2),
            width: w, height: h,
            color: color, blur: blur * scale,
            opacity: opacity, drift: drift, duration: duration
        )
    }
}

/// Generatore di numeri ripetibili (SplitMix64): a parità di seme dà sempre la stessa sequenza.
/// Serve perché la composizione del giorno **non deve cambiare** riaprendo l'app.
struct SeededNoise {
    private var state: UInt64

    init(_ seed: UInt64) { state = seed }

    /// Somma di stringhe e numeri in un seme (FNV-1a).
    static func seed(_ parts: String...) -> UInt64 {
        var h: UInt64 = 0xCBF29CE484222325
        for part in parts {
            for byte in part.utf8 {
                h = (h ^ UInt64(byte)) &* 0x100000001B3
            }
        }
        return h
    }

    mutating func unit() -> CGFloat {
        state = state &+ 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        z = z ^ (z >> 31)
        return CGFloat(z >> 11) / CGFloat(UInt64(1) << 53)
    }

    mutating func value(_ from: CGFloat, _ to: CGFloat) -> CGFloat { from + unit() * (to - from) }
    mutating func index(_ count: Int) -> Int { min(Int(unit() * CGFloat(count)), count - 1) }
}

/// Costruisce le composizioni di sfondo invece di leggerle da coordinate fisse.
///
/// Il design non viene stravolto: di ogni umore restano **il carattere** (quante macchie,
/// quanto sono grandi e sparse, quali toni) e i colori. Da settembre 2026 riempiono tutto lo
/// schermo invece di stare in una fascia.
/// Cambia solo il fatto che le posizioni si generano ogni giorno invece di essere sempre quelle.
///
/// Per ogni macchia il generatore prova più candidati e tiene il migliore: lontano dalle altre,
/// lontano dal testo, e che riequilibri la composizione. La prima macchia è la **dominante**
/// (la più grande e carica) e ogni giorno ha un appoggio diverso — è questo che rende evidente
/// che la Home di oggi non è quella di ieri.
///
/// Il numero del cursore dell'umore **non sposta niente**: alza solo un po' l'intensità del
/// colore verso gli estremi (scelta approvata, settembre 2026).
enum BlobComposer {

    // MARK: - Carattere di ogni umore

    /// Le tinte non stanno qui: sono quelle di `MoodPalette.family(…).blobs`, nei due temi.
    struct Character {
        let count: ClosedRange<Int>
        /// Fascia verticale dove pesa la composizione (frazioni di altezza).
        let band: ClosedRange<CGFloat>
        let size: ClosedRange<CGFloat>
        /// Altezza dell'ellisse in rapporto alla sua larghezza.
        let ratio: ClosedRange<CGFloat>
        let opacity: ClosedRange<Double>
        let blur: ClosedRange<CGFloat>
        /// Distanza a cui le macchie cercano di stare fra loro.
        let spacing: CGFloat
    }

    /// Dai tre impianti del design: 1a poche e ariose, 1b raccolte, 1c dense e ravvicinate.
    /// «Non saprei» tiene l'impianto di 1a, nel vetro di mare.
    ///
    /// Settembre 2026, rivisto dopo le prove sul telefono:
    /// - **niente più fasce**: le macchie riempiono tutto lo schermo, dall'alto al fondo. Prima
    ///   ogni umore stava in una fascia sua (il giallo in alto) e sotto restava bianco. Il
    ///   carattere dell'umore adesso sta in quante, quanto grandi e quanto vicine;
    /// - **più morbido**: opacità di circa un terzo più basse per tutti, il giallo ancora un
    ///   po' di più, e senza i due toni che tiravano all'arancio.
    ///
    /// 23 settembre: nel chiaro erano diventate troppo smorte (quasi la metà di prima, non un
    /// terzo). Le opacità qui restano quelle, ma nel chiaro si moltiplicano per
    /// `Tuning.lightBoost`; al buio vale `MoodPalette.darkOpacity`.
    static func character(for mood: MoodColor) -> Character {
        switch mood {
        case .leggero:
            Character(count: 6...7, band: 0.0...1.0, size: 0.58...0.98, ratio: 0.42...0.62,
                      opacity: 0.24...0.52, blur: 36...50, spacing: 0.34)
        case .pesante:
            Character(count: 7...8, band: 0.0...1.0, size: 0.32...0.62, ratio: 0.60...0.95,
                      opacity: 0.34...0.60, blur: 34...48, spacing: 0.24)
        case .pieno:
            Character(count: 8...9, band: 0.0...1.0, size: 0.28...0.54, ratio: 0.55...1.0,
                      opacity: 0.30...0.58, blur: 32...42, spacing: 0.20)
        case .nonSaprei:
            Character(count: 6...7, band: 0.0...1.0, size: 0.54...0.94, ratio: 0.40...0.58,
                      opacity: 0.32...0.64, blur: 34...48, spacing: 0.32)
        }
    }

    // MARK: - Dove sta il testo

    /// Non è un divieto: è un peso. Una macchia sfocata e chiara sotto al testo non dà
    /// fastidio, quella grande e satura sì — per questo la dominante paga di più.
    struct KeepOut {
        let x0: CGFloat, y0: CGFloat, x1: CGFloat, y1: CGFloat
        let weight: CGFloat
    }

    enum Screen {
        /// La Home: contatore in alto, la frase grande al centro, «Fatto» in basso.
        case home
        /// Le schermate di risposta del mattino (3c, 3d, 10c, 10d).
        case transition
        /// La sera (4b, 4a, 4c). Il colore **è** la risposta e deve vedersi: al centro ci sono
        /// carte bianche o poco testo, quindi si rispettano solo la domanda e i pulsanti.
        case evening

        /// Al buio (7 novembre 2026) il centro di ogni luce sta **solo** in queste fasce, in
        /// frazioni dell'altezza: le luci entrano dai bordi, in alto e in fondo, e non stanno mai
        /// dietro le scritte. Una luce sotto il testo bianco lo spegnerebbe (bianco su oro chiaro
        /// non si legge), e i pesi di `keepOuts` non bastano: una luce grande col centro accanto
        /// alla frase ci arriva sopra col bordo acceso. Provate e scartate: fasce a metà schermo,
        /// fra la frase e i tasti; dove il testo è lungo (10b, 4c, 10d) ci finivano sotto.
        /// Il resto è casuale col seme del giorno: da che parte sta la luce grande, il punto, la
        /// misura, la forma, il numero (`BlobComposer.lights`, «il posto del giorno»).
        /// La prima fascia è quella in alto, la seconda quella in fondo.
        var darkBands: [(y: ClosedRange<CGFloat>, x: ClosedRange<CGFloat>)] {
            let across = Tuning.darkInset...(1 - Tuning.darkInset)
            return switch self {
            // Non dietro la frase o la riga piccola di «STAMATTINA», misurate sulle tavole. In
            // alto non nell'angolo dell'ingranaggio, che è senza fondo (scelta di settembre):
            // bianco tenue su una luce non si vede.
            case .home: [(0.0...0.09, Tuning.darkInset...0.72), (0.95...1.04, across)]
            // Qui sotto i tasti c'è ancora un link piccolo («Dammene un altro», «Ti dico come
            // sto»): la luce in fondo entra proprio dal bordo. In cima ci sono righe piccole
            // («L'INIZIO DEL CAMBIAMENTO», «SONO LE 21:30»): la luce di sopra sta quasi tutta fuori.
            case .transition, .evening: [(-0.14...(-0.08), across), (1.0...1.07, across)]
            }
        }

        /// **Il velo dietro il testo** (12 novembre 2026, chiesto da Daniele): al buio le luci
        /// possono stare anche dietro le scritte, e sopra di loro c'è un velo nero sfumato che
        /// tiene il testo leggibile. Qui c'è la sua forma, dall'alto in basso: `at` è l'altezza
        /// (frazione dello schermo), `strength` quanto del velo c'è lì (0 niente, 1 tutto).
        /// È libero in cima e in fondo, dove non ci sono scritte da leggere sul colore: lì la
        /// luce resta piena. Sulla Home la pillola e «Parliamone» sono di vetro e «Fatto» è un
        /// tasto pieno: il velo comincia sotto di loro e finisce sopra.
        var scrim: [(at: CGFloat, strength: CGFloat)] {
            switch self {
            // Dietro la frase grande il velo è più leggero: una scritta grande si legge con
            // meno contrasto di una piccola (3 a 1 invece di 4,5 a 1), e lì il colore deve vedersi.
            // Pieno solo dietro le righe piccole: «OBIETTIVO DI OGGI» e «STAMATTINA».
            case .home: [(0, 0), (0.12, 0), (0.19, 1), (0.235, 1), (0.28, 0.72), (0.72, 0.72),
                         (0.76, 1), (0.81, 1), (0.93, 0), (1, 0)]
            // Un po' meno che dietro le righe piccole della Home: misurato, qui col velo pieno il
            // testo stava a 10 a 1 e il colore non si vedeva più.
            case .transition, .evening: [(0, 0), (0.045, 0), (0.085, 0.85), (0.90, 0.85), (0.97, 0), (1, 0)]
            }
        }

        /// Dove può stare il centro di una luce al buio, riga per riga: in alto, a metà, in
        /// fondo. A metà stanno solo sui due lati: il centro acceso resta sul bordo e dietro il
        /// testo arriva la coda, già attenuata dal velo.
        var darkRows: (top: ClosedRange<CGFloat>, middle: ClosedRange<CGFloat>, bottom: ClosedRange<CGFloat>) {
            switch self {
            case .home: (0.0...0.09, 0.30...0.72, 0.93...1.02)
            case .transition, .evening: (-0.02...0.05, 0.25...0.75, 0.95...1.03)
            }
        }

        var keepOuts: [KeepOut] {
            switch self {
            case .home:
                [KeepOut(x0: 0.05, y0: 0.055, x1: 0.95, y1: 0.125, weight: 0.40),
                 KeepOut(x0: 0.05, y0: 0.30, x1: 0.97, y1: 0.64, weight: 0.55),
                 KeepOut(x0: 0.05, y0: 0.78, x1: 0.95, y1: 0.93, weight: 0.45)]
            case .transition:
                [KeepOut(x0: 0.05, y0: 0.06, x1: 0.95, y1: 0.10, weight: 0.30),
                 KeepOut(x0: 0.05, y0: 0.16, x1: 0.95, y1: 0.52, weight: 0.55),
                 KeepOut(x0: 0.05, y0: 0.74, x1: 0.95, y1: 0.93, weight: 0.45)]
            case .evening:
                [KeepOut(x0: 0.05, y0: 0.08, x1: 0.95, y1: 0.20, weight: 0.35),
                 KeepOut(x0: 0.05, y0: 0.76, x1: 0.95, y1: 0.93, weight: 0.30)]
            }
        }
    }

    // MARK: - Manopole

    /// Valori scelti guardando il prototipo (settembre 2026). Stanno qui e non sparsi nel codice.
    private enum Tuning {
        /// Quanto il generatore è libero: allarga le fasce e prova meno candidati.
        static let variety: CGFloat = 0.80
        /// Quanto le macchie si tengono a distanza.
        static let spacing: CGFloat = 0.55
        /// Quanto evitano la zona del testo.
        static let textRespect: CGFloat = 0.35
        /// Quanto il cursore può caricare il colore. Volutamente stretto: deve **intensificare
        /// appena**, mai spostare la composizione né rendere lo sfondo cupo. Il massimo è 1:
        /// agli estremi il colore resta com'è, non si accende (settembre 2026).
        static let charge: ClosedRange<Double> = 0.86...1.0
        /// Quanto si accendono i colori **nel chiaro** rispetto alle opacità dei caratteri qui
        /// sotto. Il 19 settembre erano state quasi dimezzate e la Home chiara era diventata
        /// smorta, mentre quella scura (issue #28) ha colori pieni: il 23 settembre Daniele ha
        /// chiesto di riportarle in linea, senza che il colore smetta di dire che giornata è.
        /// Al buio non conta: lì la trasparenza la decide `MoodPalette.darkOpacity`.
        /// Nelle build di prova `-debugLightBoost 1.3` la cambia, per confrontare su una tavola.
        static let lightBoost: Double = {
            #if DEBUG
            let value = UserDefaults.standard.double(forKey: "debugLightBoost")
            if value > 0 { return value }
            #endif
            return 1.6
        }()
        /// Il tetto nel chiaro: nessuna macchia arriva a tinta piena (sono un clima, non un avviso).
        static let lightCeiling: Double = 0.88

        /// Al buio (7 novembre 2026, lo scuro definitivo): il colore è luce sul nero vero, non
        /// riempie più lo schermo. Poche luci, grandi e lontane dal testo; il carattere dell'umore
        /// resta nel numero (pesante e pieno più fitti) e nella tinta. Quante, lo decide il seme
        /// del giorno dentro questo intervallo: anche il numero cambia da un giorno all'altro.
        static func darkCount(_ mood: MoodColor) -> ClosedRange<Int> {
            switch mood {
            case .leggero, .nonSaprei: 3...4
            case .pesante, .pieno: 3...5
            }
        }
        /// Quanto il centro di una luce resta dentro il bordo, in frazioni della larghezza: fuori
        /// si vedrebbe solo la coda, che è debole, e un giallo debole è marrone.
        static let darkInset: CGFloat = 0.08
        /// Le luci sono più grandi delle macchie del chiaro: si accendono solo al centro, e la
        /// coda corta le fa sembrare più piccole di quello che sono.
        static let darkSize: CGFloat = 1.3

        // «Il posto del giorno» (11 novembre 2026, scelto da Daniele a pop-up).

        /// La luce grande non è mai più larga dello schermo: più larga, accende tutto il bordo
        /// e non si vede più da che parte sta.
        static let darkMaxWidth: CGFloat = 1.0
        /// Le luci che accompagnano quella grande le stanno accanto, entro questa distanza (in
        /// frazioni della larghezza): così l'altro capo dello stesso bordo resta buio.
        static let darkCluster: CGFloat = 0.30
        /// Quante luci stanno dalla parte opposta: nessuna un giorno su tre o su quattro,
        /// altrimenti una (due solo per pesante e pieno, che sono più fitti).
        static func darkAcross(_ mood: MoodColor, _ rnd: inout SeededNoise) -> Int {
            switch mood {
            case .leggero, .nonSaprei: [0, 1, 1][rnd.index(3)]
            case .pesante, .pieno: [0, 1, 1, 2][rnd.index(4)]
            }
        }
    }

    // MARK: - Composizione

    /// - Parameters:
    ///   - valence: la posizione del cursore (0…1), `nil` se è stato saltato. Non sposta nulla:
    ///     agli estremi alza appena l'intensità del colore.
    ///   - day: il giorno percepito dall'app. Entra nel seme: stessa giornata, stessa composizione.
    static func compose(
        mood: MoodColor,
        valence: Double?,
        screen: Screen,
        dark: Bool,
        day: Date = AppClock.shared.today,
        variant: String = "",
        around existing: [RelativeBlob] = [],
        limit: Int? = nil
    ) -> [RelativeBlob] {
        let c = character(for: mood)
        let tones = MoodPalette.family(mood, dark: dark).blobs
        var rnd = SeededNoise(SeededNoise.seed(
            "\(dayNumber(day))", "\(mood.rawValue)", "\(screen)", variant
        ))

        // Quanto il cursore era vicino a un estremo. «Piena, troppo» non sta sul cursore
        // (arriva dal testo): tiene un valore intermedio fisso.
        let extreme: Double = switch mood {
        case .pieno: 0.6
        default: valence.map { abs($0 - 0.5) * 2 } ?? 0
        }
        let charge = Tuning.charge.lowerBound
            + (Tuning.charge.upperBound - Tuning.charge.lowerBound) * extreme

        // Al buio lo sfondo del giorno ha regole sue: poche luci, col loro posto del giorno. Il
        // generatore qui è ancora intatto: nel chiaro la sequenza resta quella di sempre.
        // (Sopra una composizione che c'è già, un pensiero del momento, vale il giro qui sotto.)
        if dark, existing.isEmpty {
            return lights(mood: mood, character: c, tones: tones, screen: screen,
                          charge: charge, extreme: extreme, limit: limit, &rnd)
        }

        let grow = (Tuning.variety - 0.5) * 0.10
        let band = (c.band.lowerBound - grow)...(c.band.upperBound + grow)
        let target = c.spacing * lerp(0.55, 1.45, Tuning.spacing)
        let tries = Int(lerp(22, 9, Tuning.variety))
        let keepOuts = screen.keepOuts

        let drawn = Int(rnd.value(CGFloat(c.count.lowerBound), CGFloat(c.count.upperBound) + 0.999))
        // Al buio meno luci (7 novembre 2026), quante lo dice il seme. Il numero a caso si
        // estrae solo al buio: nel chiaro la sequenza resta quella di prima, macchia per macchia.
        let darkRange = Tuning.darkCount(mood)
        let darkCount = dark ? darkRange.lowerBound + rnd.index(darkRange.count) : drawn
        // Al buio le prime luci vanno una per fascia (in alto e in fondo), così il colore si vede
        // sempre; da quale fascia si comincia lo decide il seme.
        let firstBand = dark ? rnd.index(screen.darkBands.count) : 0
        let count = min(drawn, limit ?? drawn, darkCount)

        // L'appoggio del giorno per la dominante: tre posizioni in orizzontale, alta o bassa
        // nella fascia dell'umore. È quello che fa vedere che la composizione è cambiata.
        let sides = [rnd.value(0.02, 0.28), rnd.value(0.36, 0.64), rnd.value(0.72, 0.98)]
        let anchorX = sides[rnd.index(3)]
        let anchorY = rnd.unit() < 0.5
            ? rnd.value(band.lowerBound, lerp(band.lowerBound, band.upperBound, 0.35))
            : rnd.value(lerp(band.lowerBound, band.upperBound, 0.65), band.upperBound)

        var blobs: [RelativeBlob] = []
        for i in 0..<count {
            let dominant = i == 0
            var best = CGPoint(x: 0.5, y: (band.lowerBound + band.upperBound) / 2)
            var bestScore = -CGFloat.greatestFiniteMagnitude

            for _ in 0..<tries {
                let candidate = dark
                    ? darkCandidate(screen, band: i < screen.darkBands.count
                                        ? (firstBand + i) % screen.darkBands.count : nil, &rnd)
                    : CGPoint(x: rnd.value(-0.10, 1.10), y: rnd.value(band.lowerBound, band.upperBound))
                var score: CGFloat = 0

                // 1. respiro: distanza dalla macchia più vicina (la verticale pesa meno,
                //    lo schermo è alto e due macchie lontane in verticale si vedono vicine)
                // Contano anche le macchie già sullo schermo (`existing`): un pensiero del
                // momento cerca i vuoti lasciati dal mattino.
                if let nearest = (existing + blobs).map({ distance(candidate, CGPoint(x: $0.x, y: $0.y)) }).min() {
                    score += min(nearest / target, 1.35) * 1.25
                } else {
                    score += 1.25
                }

                // 2. rispetto del testo
                let penalty = keepOuts.map { insideness(candidate, $0) * $0.weight }.max() ?? 0
                score -= penalty * (dominant ? 2.2 : 0.7) * Tuning.textRespect * 1.6

                // 3. equilibrio: la prossima macchia viene chiamata dalla parte opposta al
                //    baricentro; la dominante insegue invece l'appoggio del giorno
                if blobs.isEmpty && existing.isEmpty {
                    score += (1 - distance(candidate, CGPoint(x: anchorX, y: anchorY))) * 1.5
                } else if blobs.isEmpty {
                    // Sopra una composizione che c'è già: nessun appoggio del giorno, conta
                    // solo trovare spazio (qui sopra).
                    score += 0
                } else {
                    let centerX = blobs.reduce(0) { $0 + $1.x } / CGFloat(blobs.count)
                    score += (1 - abs(candidate.x - (1 - centerX))) * 0.55
                }

                if score > bestScore { bestScore = score; best = candidate }
            }

            // Taglia, tono e sfocatura: la prima è la dominante, le altre calano.
            let rank = count > 1 ? CGFloat(i) / CGFloat(count - 1) : 0
            let width = lerp(c.size.upperBound, c.size.lowerBound, rank) * rnd.value(0.90, 1.12)
                * (dark ? Tuning.darkSize : 1)
            let ratio = rnd.value(c.ratio.lowerBound, c.ratio.upperBound)
            let bias = dominant ? extreme : extreme * 0.55
            let toneIndex = min(max(Int(lerp(rnd.unit() * CGFloat(tones.count) * 0.7,
                                             CGFloat(tones.count - 1), CGFloat(bias))), 0),
                                tones.count - 1)
            let lightOpacity = min(max(
                lerp(c.opacity.upperBound, c.opacity.lowerBound, Double(rank))
                    * charge * Double(rnd.value(0.92, 1.06)), 0.12), 1)

            // Al buio le tinte sono quelle scure della stessa famiglia, e la trasparenza segue
            // l'umore (issue #28): prima erano i pastelli del chiaro, tutti al 18–24%.
            blobs.append(RelativeBlob(
                x: best.x, y: best.y, width: width, height: width * ratio,
                color: Color(hex: tones[toneIndex]),
                blur: rnd.value(c.blur.lowerBound, c.blur.upperBound),
                opacity: dark
                    ? MoodPalette.darkOpacity(fromLight: lightOpacity, mood: mood)
                    : min(lightOpacity * Tuning.lightBoost, Tuning.lightCeiling),
                drift: [Drift.a, .b, .c][rnd.index(3)],
                duration: Double(rnd.value(18, 36))
            ))
        }
        return blobs
    }

    // MARK: - Al buio: il posto del giorno

    /// Lo sfondo del giorno al buio. Ogni giorno la luce grande ha **un posto suo**: in alto, in
    /// fondo o su un lato a metà schermo; a sinistra, al centro o a destra. Le altre le stanno
    /// accanto, più piccole; dalla parte opposta solo una luce piccola, o nessuna.
    ///
    /// 11 novembre 2026: «il posto del giorno». Prima c'era ogni giorno una luce grande in alto
    /// e una in fondo, e su 240 giorni uno su cinque era quasi uguale a quello prima.
    /// 12 novembre 2026: le luci possono stare **anche dietro le scritte**, perché sopra c'è il
    /// velo (`Screen.scrim`, `TextScrim`). Da qui i posti a metà schermo, sui due lati.
    private static func lights(mood: MoodColor, character c: Character, tones: [String], screen: Screen,
                               charge: Double, extreme: Double, limit: Int?,
                               _ rnd: inout SeededNoise) -> [RelativeBlob] {
        let range = Tuning.darkCount(mood)
        let count = min(range.lowerBound + rnd.index(range.count), limit ?? .max)
        guard count > 0 else { return [] }
        let rows = screen.darkRows
        let inset = Tuning.darkInset
        // Sulla Home in alto a destra c'è l'ingranaggio, senza fondo: lì niente luce grande.
        let topRight: CGFloat = screen == .home ? 0.72 : 1 - inset

        // Il posto del giorno: dieci. In alto e in fondo tre (sinistra, centro, destra); a metà
        // due, che valgono doppio: è lì che il colore passa dietro le scritte.
        let place = rnd.index(10)
        let row = place < 3 ? 0 : (place < 7 ? 1 : 2)
        let column = row == 1 ? (place < 5 ? 0 : 2) : (place < 3 ? place : place - 7)
        func spot(row: Int, column: Int) -> CGPoint {
            switch row {
            case 0:
                let third = (topRight - inset) / 3
                return CGPoint(x: inset + third * (CGFloat(column) + rnd.value(0.15, 0.85)),
                               y: rnd.value(rows.top.lowerBound, rows.top.upperBound))
            case 1:
                // Il centro sta appena fuori dal lato: dentro lo schermo entra la luce che sfuma,
                // e le prime lettere non finiscono sul punto più acceso.
                return CGPoint(x: column == 0 ? rnd.value(-0.12, 0.0) : rnd.value(1.0, 1.12),
                               y: rnd.value(rows.middle.lowerBound, rows.middle.upperBound))
            default:
                let third = (1 - 2 * inset) / 3
                return CGPoint(x: inset + third * (CGFloat(column) + rnd.value(0.15, 0.85)),
                               y: rnd.value(rows.bottom.lowerBound, rows.bottom.upperBound))
            }
        }
        let home = spot(row: row, column: column)

        let across = min(Tuning.darkAcross(mood, &rnd), max(count - 2, 0))
        let companions = count - 1 - across

        var result: [RelativeBlob] = []
        func add(at point: CGPoint, width: CGFloat, rank: CGFloat, dominant: Bool) {
            let ratio = rnd.value(c.ratio.lowerBound, c.ratio.upperBound)
            let bias = dominant ? extreme : extreme * 0.55
            let toneIndex = min(max(Int(lerp(rnd.unit() * CGFloat(tones.count) * 0.7,
                                             CGFloat(tones.count - 1), CGFloat(bias))), 0),
                                tones.count - 1)
            let lightOpacity = min(max(
                lerp(c.opacity.upperBound, c.opacity.lowerBound, Double(rank))
                    * charge * Double(rnd.value(0.92, 1.06)), 0.12), 1)
            result.append(RelativeBlob(
                x: point.x, y: point.y, width: width, height: width * ratio,
                color: Color(hex: tones[toneIndex]),
                blur: rnd.value(c.blur.lowerBound, c.blur.upperBound),
                opacity: MoodPalette.darkOpacity(fromLight: lightOpacity, mood: mood),
                drift: [Drift.a, .b, .c][rnd.index(3)],
                duration: Double(rnd.value(18, 36))
            ))
        }

        // La luce grande, al suo posto.
        add(at: home,
            width: min(c.size.upperBound * rnd.value(0.92, 1.10) * Tuning.darkSize, Tuning.darkMaxWidth),
            rank: 0, dominant: true)

        // Le compagne: accanto, via via più piccole. Fra qualche posto a caso si tiene il più
        // lontano dalle luci che ci sono già, così non si impilano. In alto e in fondo si
        // allargano lungo il bordo; a metà salgono e scendono lungo il lato.
        for index in 0..<companions {
            var best = home, bestGap: CGFloat = -1
            for _ in 0..<6 {
                let candidate: CGPoint
                if row == 1 {
                    candidate = CGPoint(x: home.x + rnd.value(-0.04, 0.04),
                                        y: min(max(home.y + rnd.value(-0.24, 0.24), 0.14), 0.86))
                } else {
                    let band = row == 0 ? rows.top : rows.bottom
                    candidate = CGPoint(
                        x: min(max(home.x + rnd.value(-Tuning.darkCluster, Tuning.darkCluster), inset),
                               row == 0 ? topRight : 1 - inset),
                        y: rnd.value(band.lowerBound, band.upperBound))
                }
                let gap = result.map { distance(CGPoint(x: $0.x, y: $0.y), candidate) }.min() ?? 1
                if gap > bestGap { bestGap = gap; best = candidate }
            }
            add(at: best,
                width: lerp(c.size.upperBound * 0.62, c.size.lowerBound, CGFloat(index) / CGFloat(max(companions - 1, 1)))
                    * rnd.value(0.90, 1.12) * Tuning.darkSize,
                rank: CGFloat(index + 1) / CGFloat(count), dominant: false)
        }

        // Dalla parte opposta: l'altro bordo e l'altro lato. Piccole. Col posto del giorno a metà,
        // in alto o in fondo lo decide il caso.
        for _ in 0..<across {
            let otherRow = row == 1 ? (rnd.unit() < 0.5 ? 0 : 2) : 2 - row
            let otherColumn = column == 1 ? (rnd.unit() < 0.5 ? 0 : 2) : 2 - column
            add(at: spot(row: otherRow, column: otherColumn),
                width: c.size.lowerBound * rnd.value(0.80, 1.05) * Tuning.darkSize,
                rank: 1, dominant: false)
        }
        return result
    }

    /// La velatura della sera prima: sta in basso, ma dalla parte **più libera** rispetto alle
    /// macchie del mattino, e si attenua dove le incrocia — altrimenti blu su pesca fa fango.
    static func eveningVeil(
        mood: MoodColor,
        over morning: [RelativeBlob],
        dark: Bool,
        day: Date = AppClock.shared.today
    ) -> RelativeBlob {
        var rnd = SeededNoise(SeededNoise.seed("\(dayNumber(day))", "sera", "\(mood.rawValue)"))
        let lowest = morning.sorted { $0.y > $1.y }.prefix(2)
        let centerX = lowest.isEmpty ? 0.5 : lowest.reduce(0) { $0 + $1.x } / CGFloat(lowest.count)
        let toTheLeft = centerX > 0.5

        var x = toTheLeft ? rnd.value(-0.12, 0.30) : rnd.value(0.70, 1.12)
        // Al buio anche la velatura è una luce: il suo centro sta dentro lo schermo.
        if dark { x = min(max(x, Tuning.darkInset), 1 - Tuning.darkInset) }
        let y = rnd.value(0.78, 1.0)
        let width = rnd.value(0.75, 1.15)

        // Valori del design 1a/1b/1c per la velatura.
        // Più tenui da quando le macchie riempiono tutto lo schermo: il fondo non è più bianco.
        var opacity: Double = switch mood {
        case .pesante: 0.24
        case .nonSaprei: 0.36
        case .pieno: 0.24
        case .leggero: 0.24
        }
        if let nearest = morning.map({ distance(CGPoint(x: x, y: y), CGPoint(x: $0.x, y: $0.y)) }).min(),
           nearest < 0.22 {
            opacity *= Double(lerp(0.55, 1, nearest / 0.22))
        }

        return RelativeBlob(
            x: x, y: y, width: width, height: width * 0.58,
            // Il colore della velatura del design (1a/1b/1c), non un tono della famiglia:
            // per il giallo il tono chiaro spariva quasi del tutto.
            color: MoodPalette.color(for: mood, dark: dark),
            blur: 56,
            // Nel chiaro si accende meno del mattino: è roba di ieri, e si deve vedere che è passata.
            opacity: dark ? opacity * 0.9 : opacity * (1 + (Tuning.lightBoost - 1) * 0.5),
            drift: .b, duration: 32
        )
    }

    // MARK: - Conti

    /// Un posto per una luce al buio: nella fascia data (o in una a caso), e dentro il bordo.
    private static func darkCandidate(_ screen: Screen, band index: Int?, _ rnd: inout SeededNoise) -> CGPoint {
        let bands = screen.darkBands
        let band = bands[index ?? rnd.index(bands.count)]
        return CGPoint(x: rnd.value(band.x.lowerBound, band.x.upperBound),
                       y: rnd.value(band.y.lowerBound, band.y.upperBound))
    }

    /// Il giorno come numero intero: due aperture dello stesso giorno danno lo stesso seme.
    private static func dayNumber(_ date: Date) -> Int {
        Int(date.timeIntervalSinceReferenceDate / 86_400)
    }

    /// La verticale pesa meno: lo schermo è alto e due macchie distanti in verticale
    /// si leggono comunque come vicine.
    private static func distance(_ a: CGPoint, _ b: CGPoint) -> CGFloat {
        hypot(a.x - b.x, (a.y - b.y) * 0.62)
    }

    /// Quanto un punto è "dentro" una zona di testo: 1 al centro, 0 fuori dal suo alone.
    private static func insideness(_ p: CGPoint, _ r: KeepOut) -> CGFloat {
        let cx = (r.x0 + r.x1) / 2, cy = (r.y0 + r.y1) / 2
        let hx = (r.x1 - r.x0) / 2 + 0.05, hy = (r.y1 - r.y0) / 2 + 0.025
        let d = max(abs(p.x - cx) / hx, abs(p.y - cy) / hy)
        return d >= 1 ? 0 : 1 - d * d
    }

    private static func lerp(_ a: CGFloat, _ b: CGFloat, _ t: CGFloat) -> CGFloat { a + (b - a) * t }
    private static func lerp(_ a: Double, _ b: Double, _ t: Double) -> Double { a + (b - a) * t }
}
