import SwiftUI

/// 10a — obiettivo completato. Non è una targhetta: la home lascia il posto a una schermata
/// piena, a livello di schermo.
///
/// Con l'albero (issue #8, ottobre 2026; la festa con l'Orbita è in `archivio/orbita/`):
/// 0. mentre si tiene premuto «Fatto», nella Home, le macchie dell'umore crescono fino a
///    riempire lo schermo (7 novembre 2026, Daniele dopo la prova sul telefono; dal 15 ottobre
///    salivano piano e sbiadivano, «La luce sale», ora tolta; le prove sono in `archivio/prove/`);
/// 1. i colori scorrono da tutto lo schermo verso il ramo dove nasce la foglia di oggi e ci si
///    spengono dentro; il fondo torna chiaro;
/// 2. compare l'albero, con tutto quello che c'era;
/// 3. lì spunta una gemma con il suo alone, che si apre nella foglia di oggi, del colore di
///    stamattina (a Daniele piace così, 15 ottobre: non toccarla);
/// 4. il numero scorre a quello nuovo, come un contachilometri; nella settimana la fascia
///    raggiunge oggi e il cerchio si riempie (#39);
/// 5. «Fatto.» e l'obiettivo; le foglie cominciano piano a muoversi appena (scelto da Daniele il
///    15 ottobre).
/// La frase che spiega l'albero compare solo la prima volta. Si tocca lo schermo per chiudere.
struct GoalCompletedView: View {
    let goalText: String?
    /// La serie **dopo** «Fatto».
    let streak: Int
    let mood: MoodColor
    let week: WeekStrip
    /// L'albero con la foglia di oggi: è l'ultima della serie.
    let tree: TreeGrowth.Tree
    let onClose: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("tree.explanationSeen") private var explanationSeen = false

    @State private var start = Date.now
    @State private var showsExplanation = false
    /// Dove nasce la foglia di oggi, nello spazio della festa: si calcola una volta, appena si sa
    /// dove sta l'albero, e lì scorrono i colori.
    @State private var leafTarget: CGPoint?

    /// I tempi della festa, in secondi.
    private enum Time {
        static let flow = 0.15, tree = 0.9, leaf = 1.2
        static let number = 2.6, row = 2.1, today = 2.9, fatto = 3.4, explanation = 3.9, close = 4.4
    }

    private var dark: Bool { colorScheme == .dark }
    private var zoom: Double { TreeView.growingZoom(pieces: tree.pieces) }

    var body: some View {
        TimelineView(.animation(paused: reduceMotion)) { timeline in
            // Con «Riduci movimento» si vede subito la schermata finale.
            let t = reduceMotion ? 20 : timeline.date.timeIntervalSince(start)
            content(t: t)
        }
        .coordinateSpace(name: "party")
        .contentShape(Rectangle())
        .onTapGesture {
            guard reduceMotion || Date.now.timeIntervalSince(start) > 1.5 else { return }
            onClose()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Fatto. \(streak) \(streak == 1 ? "giorno" : "giorni") di fila. Questa settimana: "
                            + "\(week.doneCount) \(week.doneCount == 1 ? "giorno" : "giorni").")
        .accessibilityHint("Tocca due volte per chiudere")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { onClose() }
        .onAppear {
            start = .now
            showsExplanation = !explanationSeen
            explanationSeen = true
        }
    }

    // MARK: - Schermata

    private func content(t: Double) -> some View {
        let flow = ease(clamp((t - Time.flow) / 1.2))
        let background = easeOut(clamp(t / 0.35))

        return ZStack {
            AppColors.backgroundAlt
                .opacity(background)
                .ignoresSafeArea()

            flowingColors(flow: flow)

            VStack(spacing: 0) {
                Text("OGGI")
                    .font(.app(11.5, weight: .medium))
                    .tracking(1.05)
                    .foregroundStyle(AppColors.smallText(0.42))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .opacity(appear(t, at: 1.3))

                // Quando la foglia di oggi si è aperta, l'albero comincia piano a muoversi appena.
                TreeView(tree: tree, zoom: zoom, newLeaf: clamp((t - Time.leaf) / 1.6),
                         sway: smooth(clamp((t - Time.leaf - 1.6) / 1.5)))
                    .opacity(appear(t, at: Time.tree, duration: 0.7))
                    .frame(width: 250, height: 227)
                    .background {
                        // dove nasce la foglia di oggi: è lì che scorrono i colori
                        GeometryReader { geo in
                            Color.clear
                                .onAppear { placeLeaf(in: geo.frame(in: .named("party"))) }
                                .onChange(of: geo.size) { placeLeaf(in: geo.frame(in: .named("party"))) }
                        }
                    }
                    .padding(.top, 28)

                number(t: t)
                    .padding(.top, 7)

                Text("GIORNI DI FILA")
                    .font(.app(12, weight: .medium))
                    .tracking(1.4)
                    .foregroundStyle(AppColors.smallText(0.5))
                    .opacity(appear(t, at: 1.8))

                WeekRow(week: week, today: clamp((t - Time.today) / 1.0))
                    .frame(width: 300)
                    .padding(.top, 12)
                    .opacity(appear(t, at: Time.row))

                if showsExplanation {
                    Text("Ogni foglia è un giorno fatto di fila. Il legno è tutto l'impegno che ci hai messo finora.")
                        .font(.app(15))
                        .foregroundStyle(AppColors.smallText(0.55))
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 290)
                        .padding(.top, 14)
                        .opacity(appear(t, at: Time.explanation, duration: 0.7))
                }

                Spacer(minLength: 16)

                VStack(alignment: .leading, spacing: 10) {
                    Text("Fatto.")
                        .font(.app(44, weight: .medium, relativeTo: .largeTitle))
                        .fixedSize(horizontal: false, vertical: true)
                        .tracking(-2)
                        .foregroundStyle(AppColors.ink)
                        .opacity(appear(t, at: Time.fatto))

                    if let goalText {
                        // Punteggiatura mai a inizio riga; un obiettivo lunghissimo scritto
                        // a mano non spinge via l'albero: dopo quattro righe si accorcia.
                        Text(TextFitter.display(goalText))
                            .font(.app(21, relativeTo: .title3))
                            .foregroundStyle(AppColors.secondaryText(0.52))
                            .lineLimit(4)
                            .fixedSize(horizontal: false, vertical: true)
                            .opacity(appear(t, at: Time.fatto + 0.15))
                    }

                    Text("Tocca per chiudere")
                        .font(.app(15))
                        .foregroundStyle(AppColors.smallText(0.45))
                        .padding(.top, 14)
                        .opacity(appear(t, at: Time.close))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.top, 74)
            .padding(.horizontal, AppSpacing.screenHorizontal)
            .padding(.bottom, 44)
        }
        .ignoresSafeArea(edges: .top)
    }

    /// Il numero di ieri che scorre a quello di oggi: cambia solo la cifra che cambia, quella vecchia
    /// sale e sparisce, la nuova arriva da sotto.
    private func number(t: Double) -> some View {
        let change = ease(clamp((t - Time.number) / 0.75))
        let old = Array(String(max(streak - 1, 0))), new = Array(String(streak))
        let count = max(old.count, new.count)
        let pad = { (digits: [Character]) in Array(repeating: Character(" "), count: count - digits.count) + digits }
        let from = pad(old), to = pad(new)
        return HStack(spacing: 0) {
            ForEach(0..<count, id: \.self) { i in
                ZStack {
                    Text("0").hidden()
                    if from[i] == to[i] {
                        Text(String(to[i]))
                    } else {
                        Text(String(from[i]))
                            .offset(y: -30 * change)
                            .opacity(1 - change)
                            .blur(radius: 3 * change)
                        Text(String(to[i]))
                            .offset(y: 30 * (1 - change))
                            .opacity(change)
                            .blur(radius: 3 * (1 - change))
                    }
                }
            }
        }
        .font(.app(64, weight: .medium, relativeTo: .largeTitle))
        .tracking(-3)
        .monospacedDigit()
        .foregroundStyle(AppColors.ink)
        .opacity(clamp(t / 0.4))
    }

    private func placeLeaf(in frame: CGRect) {
        let leaf = TreeView.newLeafPoint(tree, size: frame.size, zoom: zoom)
            ?? CGPoint(x: frame.width / 2, y: frame.height / 2)
        leafTarget = CGPoint(x: frame.minX + leaf.x, y: frame.minY + leaf.y)
    }

    /// Le macchie della Home, accese, che scorrono verso la gemma e ci si spengono dentro.
    private func flowingColors(flow: Double) -> some View {
        GeometryReader { geo in
            // Prima che l'albero sia al suo posto, verso il punto dove starà.
            let target = leafTarget ?? CGPoint(x: geo.size.width / 2, y: geo.size.height * 0.28)
            ZStack {
                ForEach(Self.flowSpots.indices, id: \.self) { i in
                    flowBlob(i, size: geo.size, target: target, flow: flow)
                }
            }
            .blur(radius: 60)
            .blendMode(dark ? .screen : .multiply)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }

    private static let flowSpots: [(x: CGFloat, y: CGFloat, w: CGFloat, h: CGFloat)] = [
        (0.22, 0.23, 1.05, 0.40), (0.83, 0.49, 0.95, 0.38), (0.17, 0.76, 1.0, 0.40),
        (0.8, 0.95, 1.05, 0.38), (0.5, 0.08, 0.83, 0.30),
    ]

    private func flowBlob(_ i: Int, size: CGSize, target: CGPoint, flow: Double) -> some View {
        let spot = Self.flowSpots[i]
        // I toni dell'umore nel tema di adesso, come nella Home da cui arrivano (issue #28).
        let tones = MoodPalette.family(mood, dark: dark).tones.map { Color(hex: $0) }
        let f = CGFloat(flow)
        // Partono da dove li ha lasciati la Home: sparsi su tutto lo schermo, pieni.
        let fromX = spot.x * size.width, fromY = spot.y * size.height
        let x = fromX + (target.x - fromX) * f
        let y = fromY + (target.y - fromY) * f
        let fade = 1 - clamp((flow - 0.6) / 0.4)
        return Ellipse()
            .fill(tones[i % tones.count])
            .frame(width: spot.w * size.width * 1.6, height: spot.h * size.height * 1.6)
            .scaleEffect(1 - 0.92 * f)
            .position(x: x, y: y)
            // Al buio un valore fisso, quello di prima di ottobre: dal 7 novembre 2026
            // `darkOpacity` è tarata sulle luci della Home, e sommata alla Home piena qui
            // sbiancava lo schermo.
            .opacity((dark ? 0.45 : 0.75) * fade)
    }

    // MARK: - Tempi

    private func appear(_ t: Double, at startTime: Double, duration: Double = 0.5) -> Double {
        easeOut(clamp((t - startTime) / duration))
    }

    private func clamp(_ x: Double) -> Double { min(max(x, 0), 1) }
    private func easeOut(_ x: Double) -> Double { 1 - pow(1 - x, 3) }
    private func smooth(_ x: Double) -> Double { x * x * (3 - 2 * x) }
    private func ease(_ x: Double) -> Double { x < 0.5 ? 4 * x * x * x : 1 - pow(-2 * x + 2, 3) / 2 }
}
