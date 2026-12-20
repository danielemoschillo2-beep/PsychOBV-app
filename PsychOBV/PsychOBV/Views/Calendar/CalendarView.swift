import SwiftUI
import SwiftData

/// 5a — il calendario dei giorni. Si apre dalla pillola in Home.
///
/// Non si «entra» in un mese: i mesi sono impilati in un unico scorrimento, in ordine di
/// calendario (il passato sopra, il futuro sotto). C'è sempre **tutto l'anno in corso**
/// (settembre 2026), anche senza storico.
///
/// Con l'albero (issue #8, ottobre 2026; il calendario col nastro bianco della serie è in
/// `archivio/calendario-nastro/`): **appena aperto, l'albero grande in cima**, in uno spazio suo
/// fra il numero e le lettere dei giorni, sopra il mese di oggi. **Al primo scorrimento**, in su o
/// in giù, l'albero va con un passaggio solo, in linea dritta, al suo posto piccolo davanti al
/// numero, e il suo spazio si chiude. **Lì resta** mentre si scorre: torna grande se lo si tocca,
/// oppure se ci si allontana da oggi e poi ci si torna, appena lo scorrimento si ferma; intanto il
/// calendario si rimette su oggi. Le lettere dei giorni sono una riga sola, ferma.
///
/// Daniele, 30 ottobre: sparire «non è per niente bello»; seguire lo scorrimento con un arco
/// «fa cagare»; l'albero dentro lo scorrimento lasciava un buco bianco. 4 novembre: l'albero che
/// seguiva il dito, rimpicciolendo e ricrescendo, «continua ad aprirsi e chiudersi»: due stati soli,
/// grande e piccolo. La serie si legge sull'albero: il nastro sotto i giorni non c'è più. 4 novembre,
/// sera, dopo la prova sul telefono: tornando su oggi l'albero deve tornare grande da solo. Mai
/// mentre il dito si muove, così non si riapre e richiude: solo a scorrimento fermo (iOS 18 e dopo;
/// su iOS 17 resta il tocco).
struct CalendarView: View {
    let user: User
    let onClose: () -> Void

    @Environment(\.modelContext) private var modelContext
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var months: [CalendarMonth] = []
    @State private var streak = 0
    @State private var tree: TreeGrowth.Tree?
    @State private var selected: CalendarDay?
    /// Dove sta la testa: da lì si sa dove sta l'albero grande (sotto) e quello piccolo (davanti al
    /// numero).
    @State private var headerFrame: CGRect = .zero
    /// Quanto l'albero è andato verso il numero. Lo leggono solo l'albero, il suo spazio e il suo
    /// posto nella testa: a ogni fotogramma dello scorrimento si ridisegnano loro, non i mesi.
    @State private var dock = TreeDock()
    /// Il calendario è arrivato su oggi la prima volta: da lì il primo scorrimento chiude l'albero.
    @State private var ready = false
    /// Quanto è alto lo scorrimento: serve a fermare il mese di oggi proprio sotto l'albero grande.
    @State private var viewportHeight: CGFloat = 0

    private var dark: Bool { colorScheme == .dark }

    private static let rowHeight: CGFloat = 54
    /// Di quanto deve muoversi il mese di oggi perché conti come uno scorrimento.
    private static let scrollSlop: CGFloat = 8
    /// Quanto vicino a oggi conta come «tornati su oggi» (oltre lo spazio dell'albero grande).
    private static let nearToday: CGFloat = 60
    /// Il segno dell'inizio del mese di oggi, dentro lo scorrimento.
    private static let todayID = "oggi"

    var body: some View {
        ScrollViewReader { proxy in
            ZStack(alignment: .topLeading) {
                AppColors.background.ignoresSafeArea()

                VStack(alignment: .leading, spacing: 0) {
                    header

                    ZStack(alignment: .top) {
                        ScrollView(showsIndicators: false) {
                            VStack(spacing: 0) {
                                // Lo spazio fra i mesi è sopra ogni mese e non nella lista: così il segno
                                // dell'inizio di oggi sta allo stesso livello dei mesi senza aggiungere
                                // spazio. Una lista normale e non «pigra» (4 novembre): i mesi sono al
                                // massimo qualche decina, e la lista pigra ne stimava l'altezza, così il
                                // mese di oggi si fermava centinaia di punti fuori posto.
                                VStack(alignment: .leading, spacing: 0) {
                                    ForEach(months) { month in
                                        let gap: CGFloat = month.start == months.first?.start ? 0 : 46
                                        if month.start == currentMonth {
                                            Color.clear.frame(height: gap)
                                            // L'inizio del mese di oggi: quando si muove sullo
                                            // schermo, vuol dire che si è scorso.
                                            Color.clear.frame(height: 0)
                                                .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named("mesi")).minY } action: {
                                                    todayMoved(to: $0)
                                                }
                                                .id(Self.todayID)
                                            monthView(month).id(month.start)
                                        } else {
                                            monthView(month)
                                                .padding(.top, gap)
                                                .id(month.start)
                                        }
                                    }
                                }
                                .padding(.bottom, 54)
                            }
                        }
                        .coordinateSpace(name: "mesi")
                        // Scorrimento fermo di nuovo su oggi: l'albero torna grande.
                        .onScrollStop { scrollStopped(proxy) }
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { viewportHeight = $0 }
                        // In cima allo scorrimento c'è il posto del coperchio chiuso, così gennaio non
                        // finisce sotto le lettere. Il posto non cambia mai, così le misure dello
                        // scorrimento restano ferme. Il mese di oggi sotto l'albero grande lo mette
                        // `goToToday`.
                        .contentMargins(.top, TreeDockSize.openCover(hasTree: false), for: .scrollContent)
                        // Si apre su oggi: il passato è sopra, il futuro sotto.
                        .onChange(of: months.count) {
                            Task {
                                await goToToday(proxy, animated: false)
                                ready = true
                            }
                        }
                        // Sfumatura in fondo (54px nel design): i mesi passati sfumano, non si tagliano.
                        .mask {
                            LinearGradient(stops: [.init(color: .black, location: 0.9),
                                                   .init(color: .clear, location: 1)],
                                           startPoint: .top, endPoint: .bottom)
                        }

                        // Lo spazio dell'albero grande e le lettere dei giorni sono un coperchio
                        // appoggiato sopra i mesi: i mesi ci passano sotto e il dito che parte
                        // dall'albero fa scorrere lo stesso. Non cambia le misure dello scorrimento:
                        // quando le cambiava, i mesi si spostavano da soli e l'albero con loro.
                        TopCover(dock: dock, hasTree: tree != nil) { weekdayRow }
                            .allowsHitTesting(false)
                    }
                }
                .padding(.horizontal, AppSpacing.screenHorizontal)

                if let tree {
                    MovingTree(tree: tree, dock: dock, headerFrame: headerFrame) { backToToday(proxy) }
                }
            }
            .coordinateSpace(name: "calendario")
        }
        .onAppear(perform: load)
        .sheet(item: $selected) { day in
            DayDetailView(user: user, day: day)
                .presentationDragIndicator(.visible)
                .appTextScale()
        }
    }

    private var currentMonth: Date? {
        Calendar.current.dateInterval(of: .month, for: AppClock.shared.today)?.start
    }

    private func load() {
        months = CalendarData.months(user: user, context: modelContext)
        let userID = user.id
        streak = (try? modelContext.fetch(FetchDescriptor<StreakRecord>(
            predicate: #Predicate { $0.userID == userID }
        )).first?.currentStreak) ?? 0
        tree = TreeStory.tree(user: user, context: modelContext)
    }

    /// L'inizio del mese di oggi si è mosso sullo schermo. Se l'albero è grande e a muoverlo è stato
    /// il dito (non l'app che torna su oggi), l'albero va al suo posto piccolo. Da piccolo non
    /// ricresce scorrendo: solo toccandolo.
    private func todayMoved(to y: CGFloat) {
        dock.todayY = y
        if dock.progress == 1, !dock.steering, !isNearToday(y) { dock.leftToday = true }
        guard ready, !dock.steering, tree != nil, dock.progress == 0 else { return }
        guard let rest = dock.restY else { dock.restY = y; return }
        if abs(y - rest) > Self.scrollSlop { dockTree() }
    }

    /// Il mese di oggi è più o meno dov'era quando l'albero era grande: da lì (appena sotto) fino a
    /// quando sta in cima, sotto le lettere, con l'albero piccolo.
    private func isNearToday(_ y: CGFloat) -> Bool {
        guard let rest = dock.restY else { return true }
        return y > rest - TreeDockSize.space - Self.nearToday && y < rest + Self.nearToday
    }

    /// Lo scorrimento si è fermato. Se l'albero è piccolo, ci si era allontanati da oggi e adesso ci
    /// si è tornati, l'albero torna grande e il mese di oggi si rimette sotto, come toccandolo.
    private func scrollStopped(_ proxy: ScrollViewProxy) {
        guard ready, !dock.steering, tree != nil, dock.progress == 1, dock.leftToday,
              let y = dock.todayY, isNearToday(y) else { return }
        backToToday(proxy, haptic: false)
    }

    /// L'albero va al suo posto piccolo, con un passaggio solo.
    private func dockTree() {
        guard dock.progress != 1 else { return }
        withAnimation(reduceMotion ? nil : .smooth(duration: 0.5)) { dock.progress = 1 }
    }

    /// Porta il calendario su oggi, con l'inizio del mese proprio sotto l'albero grande. Due passate:
    /// la prima arriva vicino, la seconda, quando i mesi intorno sono disegnati, al punto esatto.
    /// Il punto si dà come frazione della parte di scorrimento sotto il margine in cima (è lì che
    /// `scrollTo` misura): con `anchor: .top` il mese si fermava sotto l'albero.
    private func goToToday(_ proxy: ScrollViewProxy, animated: Bool) async {
        dock.steering = true
        defer {
            dock.restY = dock.todayY
            dock.steering = false
        }
        let margin = TreeDockSize.openCover(hasTree: false)
        let target = TreeDockSize.openCover(hasTree: tree != nil) - margin
        let visible = viewportHeight - margin
        let anchor = UnitPoint(x: 0.5, y: visible > target ? target / visible : 0)
        if animated {
            withAnimation(.smooth(duration: 0.6)) { proxy.scrollTo(Self.todayID, anchor: anchor) }
            try? await Task.sleep(for: .milliseconds(650))
        } else {
            proxy.scrollTo(Self.todayID, anchor: anchor)
            try? await Task.sleep(for: .milliseconds(60))
        }
        withAnimation(reduceMotion ? nil : .smooth(duration: 0.25)) { proxy.scrollTo(Self.todayID, anchor: anchor) }
        try? await Task.sleep(for: .milliseconds(280))
    }

    /// Toccando l'albero piccolo, o tornando su oggi scorrendo: l'albero ritorna grande e il
    /// calendario torna su oggi, insieme.
    private func backToToday(_ proxy: ScrollViewProxy, haptic: Bool = true) {
        if haptic { Haptics.soft() }
        dock.leftToday = false
        dock.steering = true
        withAnimation(reduceMotion ? nil : .smooth(duration: 0.6)) { dock.progress = 0 }
        Task { await goToToday(proxy, animated: !reduceMotion) }
    }

    // MARK: - Testa fissa

    private var header: some View {
        HStack(alignment: .bottom) {
            HStack(alignment: .bottom, spacing: 8) {
                DockSlot(dock: dock)

                Text("\(streak)")
                    .font(.app(32, weight: .semibold, relativeTo: .title))
                    .monospacedDigit()
                    .foregroundStyle(AppColors.secondaryText(0.86))

                VStack(alignment: .leading, spacing: 1) {
                    Text("GIORNI DI")
                    Text("CAMBIAMENTO")
                }
                .font(.app(10, weight: .medium))
                .tracking(0.95)
                .foregroundStyle(AppColors.smallText(0.4))
                .padding(.bottom, 1)
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("\(streak) giorni di cambiamento")

            Spacer()

            Button("Chiudi", action: onClose)
                .font(.app(15))
                .foregroundStyle(AppColors.smallText(0.6))
        }
        .padding(.top, 12)
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .named("calendario")) } action: { headerFrame = $0 }
    }

    private var weekdayRow: some View {
        HStack(spacing: 0) {
            ForEach(Array(["L", "M", "M", "G", "V", "S", "D"].enumerated()), id: \.offset) { _, day in
                Text(day)
                    .font(.app(11.5, weight: .medium))
                    .tracking(0.9)
                    .foregroundStyle(AppColors.smallText(0.35))
                    .frame(maxWidth: .infinity)
            }
        }
        .accessibilityHidden(true)
    }

    // MARK: - Un mese

    private func monthView(_ month: CalendarMonth) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(month.title)
                    .font(.app(19, weight: .medium, relativeTo: .title3))
                    .foregroundStyle(AppColors.secondaryText(0.75))

                if let note = month.longestNote {
                    Text(note)
                        .font(.app(12.5))
                        .foregroundStyle(AppColors.smallText(0.42))
                }
            }

            VStack(spacing: 0) {
                ForEach(Array(month.weeks.enumerated()), id: \.offset) { _, week in
                    HStack(spacing: 0) {
                        ForEach(0..<7, id: \.self) { column in
                            dayCell(week[column])
                                .frame(maxWidth: .infinity)
                        }
                    }
                    .frame(height: Self.rowHeight)
                }
            }
        }
    }

    // MARK: - Un giorno

    @ViewBuilder
    private func dayCell(_ day: CalendarDay?) -> some View {
        if let day {
            Button {
                guard day.hasSomething else { return }
                Haptics.soft()
                selected = day
            } label: {
                ZStack {
                    if let mood = day.mood {
                        // L'alone del colore: pieno se viene dalla sera, più tenue dal mattino.
                        // Al buio quello della sera è più alto dal 13 ottobre: coi colori nuovi, più
                        // morbidi, un alone tenue sul nero diventava marrone. Quello del mattino è
                        // uguale nei due temi.
                        // Una sfumatura e non una sfocatura: sembra uguale, ma scorrendo pesa poco.
                        let color = MoodPalette.color(for: mood, dark: dark)
                        Circle()
                            .fill(RadialGradient(stops: [.init(color: color, location: 0),
                                                         .init(color: color, location: 0.55),
                                                         .init(color: color.opacity(0), location: 1)],
                                                 center: .center, startRadius: 0, endRadius: 24))
                            .frame(width: 48, height: 48)
                            .opacity(day.moodFromEvening ? (dark ? 0.75 : 0.85) : 0.45)
                    }
                    if day.isRest {
                        Circle()
                            .strokeBorder(AppColors.ink.opacity(0.18), lineWidth: 1.2)
                            .frame(width: 34, height: 34)
                    }
                    if day.isToday {
                        Circle()
                            .strokeBorder(AppColors.ink.opacity(0.5), lineWidth: 1.5)
                            .frame(width: 44, height: 44)
                    }
                    Text("\(Calendar.current.component(.day, from: day.date))")
                        .font(.app(17, relativeTo: .body))
                        .monospacedDigit()
                        // Al buio il colore della sera è acceso: il numero chiaro non si leggeva.
                        .foregroundStyle(dark && day.mood != nil && day.moodFromEvening
                                         ? Color.black.opacity(0.85)
                                         : AppColors.ink.opacity(day.isFuture || day.isBeforeStart ? 0.22 : 0.8))
                }
            }
            .buttonStyle(.plain)
            .disabled(!day.hasSomething)
            // Il colore è informazione: con VoiceOver va detto a parole.
            .accessibilityLabel(spokenDay(day))
            .accessibilityHint(day.hasSomething ? "Apre la scheda del giorno" : "")
        } else {
            Color.clear
                .accessibilityHidden(true)
        }
    }

    /// «7 novembre, oggi, bene»: la data e, se c'è, la parola dell'umore di quel giorno.
    private func spokenDay(_ day: CalendarDay) -> String {
        var parts = [day.date.formatted(.dateTime.day().month(.wide).locale(Locale(identifier: "it_IT")))]
        if day.isToday { parts.append("oggi") }
        if day.isRest { parts.append("giorno libero") }
        switch day.mood {
        case .leggero: parts.append("bene")
        case .pesante: parts.append("pesante")
        case .pieno: parts.append("pieno")
        case .nonSaprei: parts.append("non saprei")
        case nil: break
        }
        return parts.joined(separator: ", ")
    }
}

// MARK: - L'albero che segue lo scorrimento

/// Quanto l'albero del calendario è andato verso il numero: 0 grande al suo posto, 1 piccolo. Va
/// dall'uno all'altro solo con un'animazione, mai seguendo il dito.
@Observable
final class TreeDock {
    var progress: Double = 0
    /// Dove sta adesso l'inizio del mese di oggi. Cambia a ogni fotogramma dello scorrimento: non
    /// osservato, così non ridisegna niente.
    @ObservationIgnored var todayY: CGFloat?
    /// Dov'era quando il calendario si è fermato su oggi: spostarsi da lì vuol dire aver scorso.
    @ObservationIgnored var restY: CGFloat?
    /// L'app sta portando il calendario su oggi: quello scorrimento non chiude l'albero.
    @ObservationIgnored var steering = false
    /// Con l'albero piccolo ci si è allontanati da oggi: tornandoci, l'albero torna grande.
    @ObservationIgnored var leftToday = false
}

private extension View {
    /// Quando lo scorrimento si ferma del tutto: il dito si è alzato e i mesi non scivolano più.
    /// Su iOS 17 non c'è: lì l'albero torna grande solo toccandolo.
    @ViewBuilder
    func onScrollStop(_ action: @escaping () -> Void) -> some View {
        if #available(iOS 18.0, *) {
            onScrollPhaseChange { old, new in
                if new == .idle, old != .idle { action() }
            }
        } else {
            self
        }
    }
}

private enum TreeDockSize {
    static let tree = CGSize(width: 250, height: 227)
    /// Lo spazio dell'albero grande, con un po' d'aria sotto.
    static let space: CGFloat = 227 + 8
    /// Il posto dell'albero piccolo, davanti al numero.
    static let docked = CGSize(width: 46, height: 42)
    /// Le lettere dei giorni con la loro aria, e la sfumatura sotto.
    static let letters: CGFloat = 18 + 15 + 2
    static let fade: CGFloat = 10

    /// Quanto è alto il coperchio da aperto, con l'albero grande: lì sotto comincia il mese di oggi.
    static func openCover(hasTree: Bool) -> CGFloat {
        (hasTree ? space : 0) + letters + fade
    }
}

/// Il coperchio sopra i mesi: lo spazio dell'albero grande, che si chiude mentre l'albero va verso
/// il numero (e i mesi sotto si scoprono, senza muoversi), le lettere dei giorni e una sfumatura
/// sotto, dove i mesi passano.
private struct TopCover<Letters: View>: View {
    let dock: TreeDock
    let hasTree: Bool
    @ViewBuilder let letters: () -> Letters

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 0) {
                Color.clear.frame(height: hasTree ? TreeDockSize.space * (1 - dock.progress) : 0)
                letters()
                    .frame(height: 15)
                    .padding(.top, 18)
                    .padding(.bottom, 2)
            }
            .background(AppColors.background)
            LinearGradient(colors: [AppColors.background, AppColors.background.opacity(0)],
                           startPoint: .top, endPoint: .bottom)
                .frame(height: TreeDockSize.fade)
        }
    }
}

/// Il posto dell'albero piccolo nella testa, davanti al numero: si apre mentre l'albero arriva.
private struct DockSlot: View {
    let dock: TreeDock

    var body: some View {
        Color.clear
            .frame(width: (TreeDockSize.docked.width + 4) * dock.progress, height: 1)
            .padding(.trailing, -8 * (1 - dock.progress))
    }
}

/// L'albero, fra grande nel suo spazio sotto la testa e piccolo davanti al numero. Le due posizioni
/// dipendono solo dalla testa, che non si muove: in mezzo va in linea dritta, e si sposta e si
/// rimpicciolisce senza ridisegnarsi. Piccolo, si tocca.
private struct MovingTree: View {
    let tree: TreeGrowth.Tree
    let dock: TreeDock
    let headerFrame: CGRect
    let onTap: () -> Void

    var body: some View {
        let e = dock.progress
        let size = TreeDockSize.tree
        let big = CGRect(x: headerFrame.midX - size.width / 2, y: headerFrame.maxY + 6,
                         width: size.width, height: size.height)
        let small = CGRect(x: headerFrame.minX - 6, y: headerFrame.maxY - TreeDockSize.docked.height + 2,
                           width: TreeDockSize.docked.width, height: TreeDockSize.docked.height)
        let center = CGPoint(x: big.midX + (small.midX - big.midX) * e, y: big.midY + (small.midY - big.midY) * e)
        let scale = 1 + (small.width / big.width - 1) * e
        TreeView(tree: tree, zoom: TreeView.growingZoom(pieces: tree.pieces))
            .frame(width: size.width, height: size.height)
            .scaleEffect(scale)
            // Il tocco solo dove sta l'albero, grande quanto si vede: messo dopo `position` copriva
            // tutto lo schermo, e da piccolo fermava lo scorrimento e rubava il tocco ai giorni.
            .frame(width: size.width * scale, height: size.height * scale)
            .contentShape(Rectangle())
            .onTapGesture {
                guard e > 0.5 else { return }
                onTap()
            }
            .allowsHitTesting(e > 0.5)
            .position(center)
            .opacity(headerFrame == .zero ? 0 : 1)
            .accessibilityElement()
            .accessibilityLabel("Il tuo albero: \(tree.pieces) giorni fatti in tutto, "
                                + "\(tree.leaves.count) \(tree.leaves.count == 1 ? "foglia" : "foglie") nei giorni di fila di adesso.")
            .accessibilityHint(e > 0.5 ? "Torna a oggi" : "")
            .accessibilityAddTraits(e > 0.5 ? .isButton : [])
    }
}
