import SwiftUI
import SwiftData

/// 1a / 1b / 1c — la schermata che si vede durante il giorno.
/// Nessun selettore di colore: il colore arriva da solo, dal racconto del mattino (in alto)
/// e dall'umore della sera prima (velatura in basso).
struct HomeView: View {
    let user: User

    @Environment(\.modelContext) private var modelContext
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var viewModel = HomeViewModel()
    /// Quanto è stato tenuto premuto «Fatto» (0…1): fa allargare le macchie dello sfondo.
    @State private var holdProgress: CGFloat = 0
    /// Appena sbloccata l'app, le macchie partono larghe e si posano: la Home non compare di
    /// colpo, arriva (issue #27).
    @State private var unlockBloom: CGFloat = 0
    /// Il calendario dei giorni (5a), che si apre dal contatore.
    @State private var showsCalendar = false
    /// Il pensiero del momento (issue #14), che si apre dal tasto accanto a «Fatto».
    @State private var showsMoment = false
    /// Le impostazioni (8a), dalla rotellina accanto a «Parliamone».
    @State private var showsSettings = false
    /// La scheda di oggi (5b), dalla riga «STAMATTINA»: lì si legge tutto il racconto.
    @State private var todayCard: CalendarDay?

    var body: some View {
        ZStack {
            AppColors.backgroundAlt.ignoresSafeArea()

            // Mentre si tiene premuto «Fatto» le macchie dell'umore crescono fino a riempire lo
            // schermo, poi si apre la festa (7 novembre 2026, Daniele: prende il posto di «La luce
            // sale» del 15 ottobre, dove i colori salivano e sbiadivano). Niente opacità né
            // spostamento sul livello intero: ogni macchia cresce per conto suo (issue #35).
            HomeBackground(
                morningMood: viewModel.morningMood,
                morningValence: viewModel.morningValence,
                previousEveningMood: viewModel.previousEveningMood,
                tonightMood: viewModel.tonightMood,
                tonightValence: viewModel.tonightValence,
                moment: viewModel.latestMoment,
                dark: colorScheme == .dark,
                bloom: max(holdProgress, unlockBloom)
            )

            content

            switch viewModel.panel {
            case .done:
                GoalCompletedView(
                    goalText: viewModel.goalText,
                    streak: viewModel.streak,
                    mood: viewModel.morningMood ?? .nonSaprei,
                    week: viewModel.week,
                    tree: viewModel.celebrationTree ?? TreeGrowth.tree(pieces: 0, series: []),
                    onClose: {
                        viewModel.panel = .none
                        // Dietro la festa lo schermo era tutto acceso: si ritira piano.
                        withAnimation(.easeInOut(duration: 1.1)) { holdProgress = 0 }
                    }
                )
                .transition(.opacity)
            case .confirm:
                TalkConfirmView(
                    onConfirm: { viewModel.panel = .talk },
                    onCancel: { viewModel.panel = .none }
                )
                .transition(.opacity)
            case .talk:
                TalkView(user: user) { viewModel.panel = .none }
                    .transition(.opacity)
            case .none:
                EmptyView()
            }
        }
        .animation(.easeInOut(duration: 0.4), value: viewModel.panel)
        // Con Parliamone aperta l'app non cambia schermata da sola (vedi `TalkSession`).
        .onChange(of: viewModel.panel) { _, panel in
            TalkSession.isOpen = panel == .confirm || panel == .talk
        }
        .onDisappear { TalkSession.isOpen = false }
        // Il tetto al corpo del testo va rimesso a ogni schermata che si apre per conto suo:
        // non lo eredita da quella che la presenta.
        .fullScreenCover(isPresented: $showsCalendar) {
            CalendarView(user: user) { showsCalendar = false }
                .appTextScale()
        }
        .fullScreenCover(isPresented: $showsSettings) {
            SettingsView(user: user) { showsSettings = false }
                .appTextScale()
        }
        .sheet(item: $todayCard) { day in
            DayDetailView(user: user, day: day)
                .presentationDragIndicator(.visible)
                .appTextScale()
        }
        .fullScreenCover(isPresented: $showsMoment) {
            MomentView(user: user) { outcome in
                showsMoment = false
                switch outcome {
                case .saved:
                    // Il colore nuovo spunta quando la Home è di nuovo tutta visibile (la chiusura
                    // della schermata dura circa mezzo secondo), e lentamente: si deve vedere nascere.
                    Task {
                        try? await Task.sleep(for: .milliseconds(650))
                        withAnimation(.momentSprout) { viewModel.reloadMoods() }
                    }
                case .savedAfterSupport:
                    // Dopo la pagina di supporto il colore è già al suo posto: niente effetti.
                    viewModel.reloadMoods()
                case .closed:
                    break
                }
            }
            .appTextScale()
        }
        .onChange(of: AppLock.shared.openings) { _, _ in
            unlockBloom = reduceMotion ? 0 : 0.45
            withAnimation(.timingCurve(0.16, 0.84, 0.28, 1, duration: 1.5)) { unlockBloom = 0 }
        }
        .onAppear {
            viewModel.load(context: modelContext, user: user)
            #if DEBUG
            // `-debugHoldProgress 0.6`: ferma «Fatto» a metà pressione, per controllare un fotogramma.
            let frozen = UserDefaults.standard.double(forKey: "debugHoldProgress")
            if frozen > 0 { holdProgress = frozen }
            // `-debugShowCelebration YES`: apre subito la festa di «Fatto», senza segnare nulla.
            if UserDefaults.standard.bool(forKey: "debugShowCelebration") { viewModel.panel = .done }
            #endif
        }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 0) {
            topBar
                .padding(.top, 12)

            // Tutto lo spazio fra il contatore e il racconto: il testo si adatta lì dentro.
            goalBlock
                .padding(.vertical, 20)
                .frame(maxHeight: .infinity)

            // Nel giorno del supporto la riga non c'è: le parole di stamattina non tornano sotto gli
            // occhi a ogni apertura, e non le legge chi guarda il telefono. Il colore resta (deciso
            // da Daniele, 30 settembre 2026).
            if let story = viewModel.morningStory, viewModel.todayOutcome != .support {
                // Qui ne sta una riga: toccandola si apre la scheda di oggi, la stessa del
                // calendario, col racconto intero (deciso da Daniele, 30 settembre 2026).
                Button {
                    todayCard = CalendarData.day(AppClock.shared.today, user: user, context: modelContext)
                } label: {
                    storyBlock(story)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint("Apre la scheda di oggi, con tutto quello che hai scritto")
                .padding(.bottom, 20)
            }

            bottomActions
        }
        .padding(.horizontal, AppSpacing.screenHorizontal)
        .padding(.bottom, 56)
    }

    /// «Fatto» e, accanto, il tasto del pensiero del momento. Quando «Fatto» non c'è (obiettivo
    /// fatto, giorno libero, giornata piena) il pensiero prende tutta la larghezza: resta
    /// sempre raggiungibile, anche la sera.
    @ViewBuilder
    private var bottomActions: some View {
        if viewModel.hasGoal && !viewModel.isGoalCompleted {
            HStack(spacing: 10) {
                // Si tiene premuto: un tocco per sbaglio non segna l'obiettivo.
                HoldToCompleteButton(title: "Fatto", progress: $holdProgress) {
                    viewModel.markDone()
                }
                momentButton(wide: false)
                    // Mentre «Fatto» si scioglie, il pensiero si fa da parte.
                    .opacity(1 - Double(holdProgress))
            }
        } else {
            momentButton(wide: true)
        }
    }

    private func momentButton(wide: Bool) -> some View {
        Button {
            Haptics.soft()
            showsMoment = true
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "pencil.line")
                    .font(.system(size: 18, weight: .medium))
                if wide {
                    Text("Come va adesso?")
                        .font(.app(17))
                }
            }
            .foregroundStyle(AppColors.secondaryText(0.78))
            .frame(maxWidth: wide ? .infinity : nil)
            .frame(width: wide ? nil : 60, height: 60)
            .background {
                ZStack {
                    RoundedRectangle(cornerRadius: AppSpacing.cardRadius).fill(.ultraThinMaterial)
                    RoundedRectangle(cornerRadius: AppSpacing.cardRadius)
                        .fill(AppColors.glassTint(0.7))
                }
            }
            .overlay(
                RoundedRectangle(cornerRadius: AppSpacing.cardRadius)
                    .strokeBorder(AppColors.ink.opacity(0.08), lineWidth: 1)
            )
        }
        .buttonStyle(SoftCardStyle())
        .accessibilityLabel("Come va adesso?")
        .accessibilityHint("Annota come stai in questo momento")
    }

    /// Contatore a sinistra (si tocca: apre il calendario), impostazioni e "Parliamone" a destra.
    ///
    /// Col testo grande in una riga sola non ci stanno: «CAMBIAMENTO» si spezzava a metà. Allora
    /// il contatore va sopra e «Parliamone» sotto, una cosa per riga. Si guarda lo spazio vero,
    /// non la grandezza del testo: fino al 7 novembre 2026 si andava a capo solo dai corpi di
    /// accessibilità, e al corpo normale più grande la pillola tagliava «CAMBIAM…».
    private var topBar: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .center) {
                counterButton
                Spacer(minLength: 0)
                topActions
            }
            VStack(alignment: .leading, spacing: 12) {
                counterButton
                    .frame(maxWidth: .infinity, alignment: .leading)
                topActions
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
    }

    private var counterButton: some View {
        Button {
            Haptics.soft()
            showsCalendar = true
        } label: {
            counter
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(viewModel.streak) giorni di cambiamento. Questa settimana: "
                            + "\(viewModel.week.doneCount) \(viewModel.week.doneCount == 1 ? "giorno fatto" : "giorni fatti").")
        .accessibilityHint("Apre il calendario dei giorni")
    }

    private var topActions: some View {
        HStack(spacing: 4) {
            talkButton
            settingsButton
        }
    }

    /// La rotellina delle impostazioni, nell'angolo in alto a destra: piccola e senza fondo, così
    /// non fa concorrenza a «Parliamone» e la Home resta dell'obiettivo. Il design non dice da
    /// dove si aprono le impostazioni: scelta di settembre 2026 (prima stava fra il contatore e
    /// «Parliamone», in mezzo alla barra, e schiacciava «Parliamone» su due righe).
    private var settingsButton: some View {
        Button {
            Haptics.soft()
            showsSettings = true
        } label: {
            Image(systemName: "gearshape")
                .font(.system(size: 18, weight: .regular))
                .foregroundStyle(AppColors.secondaryText(0.55))
                .frame(width: 34, height: 46)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Impostazioni")
    }

    /// Il contatore (issue #8, il «modo 2» scelto da Daniele il 13 ottobre): una pillola come
    /// «Parliamone», così si capisce che si tocca. Dentro la foglia del colore di stamattina, il
    /// numero, e sotto la settimana unita in piccolo, la stessa della festa. Mentre si tiene
    /// premuto «Fatto» il cerchio di oggi si riempie e la fascia lo raggiunge. Al posto
    /// dell'Orbita piccola (in `archivio/orbita/`).
    private var counter: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .center, spacing: 7) {
                LeafMark(mood: viewModel.morningMood ?? .nonSaprei)
                    .frame(width: 26, height: 26)

                Text("\(viewModel.streak)")
                    .font(.app(26, weight: .semibold, relativeTo: .title))
                    .monospacedDigit()
                    .foregroundStyle(AppColors.secondaryText(0.86))

                VStack(alignment: .leading, spacing: 1) {
                    Text("GIORNI DI")
                    Text("CAMBIAMENTO")
                }
                .font(.app(9, weight: .medium))
                .tracking(0.85)
                .foregroundStyle(AppColors.smallText(0.5, onColor: true))
            }

            WeekRow(week: pillWeek, today: viewModel.isGoalCompleted ? 1 : Double(holdProgress), letters: false)
                .frame(width: 120)
                .padding(.leading, -2)
        }
        .padding(.top, 9)
        .padding(.bottom, 9)
        .padding(.leading, 10)
        .padding(.trailing, 14)
        // Lo stesso fondo di «Parliamone».
        .background {
            ZStack {
                RoundedRectangle(cornerRadius: 20).fill(.ultraThinMaterial)
                RoundedRectangle(cornerRadius: 20).fill(AppColors.glassTint(0.78))
                RoundedRectangle(cornerRadius: 20).strokeBorder(AppColors.glassEdge, lineWidth: 1)
            }
        }
        .compositingGroup()
        .shadow(color: AppColors.ink.opacity(0.06), radius: 6, y: 1)
    }

    /// La settimana della pillola: finché oggi non è fatto, il cerchio di oggi è pronto a
    /// riempirsi del colore di stamattina mentre si tiene premuto «Fatto».
    private var pillWeek: WeekStrip {
        var week = viewModel.week
        if viewModel.hasGoal, !viewModel.isGoalCompleted, week.days.indices.contains(week.todayIndex) {
            week.days[week.todayIndex] = .done(viewModel.morningMood ?? .nonSaprei)
        }
        return week
    }

    private var talkButton: some View {
        Button {
            viewModel.panel = .confirm
        } label: {
                Text("Parliamone")
                    .font(.app(15))
                    // Mai su due righe, anche se la barra si stringe.
                    .lineLimit(1)
                    .fixedSize()
                    .foregroundStyle(AppColors.secondaryText(0.78))
                    .padding(.vertical, 12)
                    .padding(.horizontal, 20)
                    // rgba(255,255,255,.78) + backdrop-filter: blur(10px) nel design.
                    // Entrambi i livelli stanno *dietro* al testo, non sopra.
                    .background {
                        ZStack {
                            Capsule().fill(.ultraThinMaterial)
                            Capsule().fill(AppColors.glassTint(0.78))
                            Capsule().strokeBorder(AppColors.glassEdge, lineWidth: 1)
                        }
                    }
                .compositingGroup()
                .shadow(color: AppColors.ink.opacity(0.06), radius: 6, y: 1)
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var goalBlock: some View {
        if viewModel.startsTomorrow {
            tomorrowBlock
        } else if let reason = viewModel.noGoalReason {
            noGoalBlock(reason, outcome: viewModel.todayOutcome)
        } else {
            // Parole mai spezzate, punteggiatura mai a inizio riga, sempre dentro lo schermo:
            // vedi `TextFitter`. 73 è la grandezza del design, 34 la minima di lettura.
            FittingText(
                text: viewModel.goalText ?? "",
                style: .init(size: 73, minimumSize: 34, weight: .medium, tracking: -3, relativeTo: .largeTitle)
            ) {
                Text("OBIETTIVO DI OGGI")
                    .font(.app(12.5, weight: .medium))
                    .tracking(1.3)
                    .foregroundStyle(AppColors.smallText(0.42, onColor: true))
            }
        }
    }

    /// La sera dell'onboarding fatto tardi (#21): al posto dell'obiettivo, quello di domani
    /// (se è stato scelto) o «Si comincia domani.». Frasi **di test**.
    private var tomorrowBlock: some View {
        FittingText(
            text: viewModel.tomorrowGoal ?? "Si comincia domani.",
            style: .init(size: 56, minimumSize: 30, weight: .medium, tracking: -2, relativeTo: .largeTitle)
        ) {
            Text("DOMANI")
                .font(.app(12.5, weight: .medium))
                .tracking(1.3)
                .foregroundStyle(AppColors.smallText(0.42, onColor: true))
        } footer: {
            Text(viewModel.tomorrowGoal == nil
                 ? "Domattina ti chiedo com'è partita la giornata."
                 : "Domattina, dopo il check-in, la ritrovi qui.")
                .font(.app(21, relativeTo: .title3))
                .foregroundStyle(AppColors.secondaryText(0.6))
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// Giorni senza obiettivo (giornata piena o pausa). Il design non prevede questo stato
    /// della Home: le frasi sono **provvisorie, di test**, da rivedere. I giorni nuovi della
    /// Fase 9 si salvano come pausa (la serie non si muove) e si riconoscono dalla prima risposta
    /// dell'app; le loro frasi le ha scelte Daniele il 29 settembre 2026.
    private func noGoalBlock(_ reason: GoalGenerationMode, outcome: CheckInOutcome?) -> some View {
        let copy: (title: String, body: String) = switch (reason, outcome) {
        case (_, .pauseProposed):
            ("Oggi è un giorno di pausa.", "L'hai scelto tu. I tuoi giorni di fila restano come sono.")
        case (_, .grave):
            ("Oggi niente obiettivo.", "Va bene così. I tuoi giorni di fila restano come sono.")
        case (_, .support):
            ("Oggi niente obiettivo.", "Parliamone è qui sopra, quando vuoi.")
        case (.pause, _):
            ("Oggi è il tuo giorno libero.", "Prenditelo per te. I tuoi giorni di fila restano come sono.")
        default:
            ("Oggi niente obiettivo.", "La giornata è già piena così.")
        }

        return FittingText(
            text: copy.title,
            style: .init(size: 56, minimumSize: 30, weight: .medium, tracking: -2, relativeTo: .largeTitle)
        ) {
            Text("OGGI")
                .font(.app(12.5, weight: .medium))
                .tracking(1.3)
                .foregroundStyle(AppColors.smallText(0.42, onColor: true))
        } footer: {
            Text(copy.body)
                .font(.app(21, relativeTo: .title3))
                .foregroundStyle(AppColors.secondaryText(0.6))
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// Una riga sola e discreta: la Home resta dell'obiettivo, il racconto è solo un richiamo.
    private func storyBlock(_ story: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text("STAMATTINA")
                .font(.app(11, weight: .medium))
                .tracking(1.05)
                .foregroundStyle(AppColors.smallText(0.36, onColor: true))
                .fixedSize()

            Text(story)
                .font(.app(16, relativeTo: .callout))
                .foregroundStyle(AppColors.smallText(0.56, onColor: true))
                .lineLimit(1)
                .truncationMode(.tail)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
