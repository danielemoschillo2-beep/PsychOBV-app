#if DEBUG
import SwiftUI
import SwiftData

/// Galleria delle schermate: si apre dagli strumenti di test e permette di entrare in una
/// schermata qualsiasi senza rifare tutto il giro (check-in, sera, feste, giorno saltato…).
///
/// Lavora su un **database finto in memoria**, con un utente e una giornata di prova: quello
/// che si tocca qui non finisce nei dati veri e sparisce alla chiusura dell'app.
struct DebugScreenGallery: View {
    @Environment(\.dismiss) private var dismiss
    @State private var shown: Screen?

    var body: some View {
        NavigationStack {
            List {
                ForEach(Screen.Group.allCases, id: \.self) { group in
                    Section(group.title) {
                        ForEach(Screen.allCases.filter { $0.group == group }) { screen in
                            Button(screen.title) {
                                screen.prepareSample()
                                shown = screen
                            }
                        }
                    }
                }
            }
            .navigationTitle("Schermate")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Chiudi") { dismiss() }
                }
            }
        }
        .fullScreenCover(item: $shown) { screen in
            DebugScreenHost(screen: screen) { shown = nil }
                .appTextScale()
        }
    }

    // MARK: - Elenco

    enum Screen: String, CaseIterable, Identifiable {
        case onboardingFlow, onboardingNotice, onboardingName, onboardingMood, onboardingTrusted
        case intro, story, moodSlider, thinking, appGoal, userGoal, userGoalAfterRerolls, fullDay, pauseDay
        case commitment, appGoalFullDay, pauseProposal, graveNews, support
        case missedWithShield, missedNoShield, lostMomentum
        case lateStart, lateStartTomorrowFree, tomorrowGoal, firstDayPause
        case eveningFlow, eveningMood, eveningWords, eveningClosing, eveningSupport
        case home, homeCommitment, homePause, homeGrave, homeSupport
        case celebration, talk, talkPage, talkBreathe, talkMessage
        case moment, calendar, settings, settingsTime, settingsNotTherapy, lockScreen, lockSettings, dataRecovery

        var id: String { rawValue }

        enum Group: String, CaseIterable {
            case onboarding, morning, evening, home

            var title: String {
                switch self {
                case .onboarding: "Onboarding"
                case .morning: "Mattino"
                case .evening: "Sera"
                case .home: "Home e feste"
                }
            }
        }

        var group: Group {
            switch self {
            case .onboardingFlow, .onboardingNotice, .onboardingName, .onboardingMood, .onboardingTrusted: .onboarding
            case .intro, .story, .moodSlider, .thinking, .appGoal, .userGoal, .userGoalAfterRerolls,
                 .fullDay, .pauseDay, .missedWithShield, .missedNoShield, .lostMomentum,
                 .commitment, .appGoalFullDay, .pauseProposal, .graveNews, .support,
                 .lateStart, .lateStartTomorrowFree, .tomorrowGoal, .firstDayPause: .morning
            case .eveningFlow, .eveningMood, .eveningWords, .eveningClosing, .eveningSupport: .evening
            case .home, .homeCommitment, .homePause, .homeGrave, .homeSupport,
                 .celebration, .talk, .talkPage, .talkBreathe, .talkMessage,
                 .moment, .calendar, .settings, .settingsTime, .settingsNotTherapy, .lockScreen, .lockSettings, .dataRecovery: .home
            }
        }

        var title: String {
            switch self {
            case .onboardingFlow: "Onboarding completo (nome, 2a → 2f)"
            case .onboardingName: "Il nome (passo 6)"
            case .onboardingNotice: "Prima di cominciare — non sostituisce una terapia"
            case .onboardingMood: "2c — il colore di partenza (cursore)"
            case .onboardingTrusted: "2e — la persona di fiducia"
            case .intro: "Spiegazione della prima volta"
            case .story: "3a — il racconto"
            case .moodSlider: "3b — cursore dell'umore"
            case .thinking: "3c — sto leggendo (attesa)"
            case .appGoal: "3c — l'obiettivo scritto dall'app"
            case .userGoal: "3d — l'obiettivo lo scrivi tu"
            case .userGoalAfterRerolls: "3d — dopo due «Dammene un altro»"
            case .fullDay: "10c — giornata già piena"
            case .commitment: "Oggi c'è già — l'impegno è l'obiettivo"
            case .appGoalFullDay: "3c — giornata piena, dopo un periodo tranquillo"
            case .pauseProposal: "Pausa proposta, dopo tre giorni faticosi"
            case .graveNews: "Fatto grave — «Mi dispiace»"
            case .support: "Supporto — parole di rischio (bozza)"
            case .pauseDay: "10d — giorno libero"
            case .missedWithShield: "10b — cosa è successo (con scudo)"
            case .missedNoShield: "10b — cosa è successo (5 giorni, niente scudo)"
            case .lostMomentum: "10b — lo slancio perso (le foglie cadono)"
            case .lateStart: "Onboarding tardi — la scelta (#21)"
            case .lateStartTomorrowFree: "Onboarding tardi — domani è il giorno libero"
            case .tomorrowGoal: "Onboarding tardi — una cosa per domani"
            case .firstDayPause: "Primo giorno = giorno libero (#16)"
            case .eveningFlow: "Sera completa (cursore → parole → buonanotte)"
            case .eveningMood: "4b — il colore della sera"
            case .eveningWords: "4a — le parole della sera"
            case .eveningClosing: "4c — buonanotte"
            case .eveningSupport: "Supporto — dopo la sera o un pensiero (bozza)"
            case .home: "Home"
            case .homeCommitment: "Home — oggi c'è già l'esame"
            case .homePause: "Home — pausa presa"
            case .homeGrave: "Home — fatto grave, per oggi niente"
            case .homeSupport: "Home — dopo il supporto"
            case .celebration: "10a — la festa di «Fatto»"
            case .talk: "7d — Parliamone, la conferma"
            case .talkPage: "7a — Parliamone, la pagina"
            case .talkBreathe: "7b — il respiro"
            case .talkMessage: "7c — il messaggio"
            case .moment: "Pensiero del momento (#14)"
            case .settings: "8a — impostazioni"
            case .settingsTime: "8b — spostare un orario (la sera)"
            case .settingsNotTherapy: "8a — Cosa non è"
            case .lockScreen: "Blocco — la schermata del codice (qualunque codice)"
            case .lockSettings: "Blocco — impostazioni (tocca davvero il blocco)"
            case .dataRecovery: "Dati che non si aprono — recupero (finta)"
            case .calendar: "5a — il calendario (tocca un giorno per 5b)"
            }
        }
    }
}

extension DebugScreenGallery.Screen {
    /// Prima di aprirla: le Home dei giorni nuovi hanno bisogno della loro giornata nei dati finti.
    func prepareSample() {
        let sample = DebugSampleData.shared
        switch self {
        case .home: sample.setToday(.goal)
        case .homeCommitment: sample.setToday(.commitment)
        case .homePause: sample.setToday(.pauseTaken)
        case .homeGrave: sample.setToday(.grave)
        case .homeSupport: sample.setToday(.support)
        default: break
        }
    }
}

// MARK: - Aperta all'avvio

extension DebugScreenGallery {
    /// `-debugScreen nome` all'avvio: si entra subito in quella schermata, senza passare dal
    /// pannello. Per le tavole di schermate (`nome` è il caso di `Screen`, es. `moodSlider`).
    static let launchScreen: Screen? = {
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: "-debugScreen"), index + 1 < arguments.count else { return nil }
        return Screen(rawValue: arguments[index + 1])
    }()

    static func launchView(_ screen: Screen, onClose: @escaping () -> Void) -> some View {
        screen.prepareSample()
        return DebugScreenHost(screen: screen, onClose: onClose)
            .appTextScale()
    }
}

// MARK: - La schermata aperta

private struct DebugScreenHost: View {
    let screen: DebugScreenGallery.Screen
    let onClose: () -> Void

    @State private var morning = MorningCheckInViewModel()
    @State private var evening = EveningCheckInViewModel()
    @State private var onboarding = OnboardingViewModel()
    @State private var moodValue = 0.5
    @State private var hasMovedMood = false
    @State private var holdProgress: CGFloat = 0
    @Environment(\.colorScheme) private var colorScheme

    private let sample = DebugSampleData.shared

    var body: some View {
        ZStack(alignment: .topTrailing) {
            content
                .modelContainer(sample.container)

            Button(action: onClose) {
                Text("Chiudi")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(.white)
                    .padding(.vertical, 8)
                    .padding(.horizontal, 14)
                    .background(Capsule().fill(.black.opacity(0.55)))
            }
            .padding(.top, 8)
            .padding(.trailing, 14)
        }
        .onAppear {
            morning.start(context: sample.container.mainContext, user: sample.user)
            evening.start(context: sample.container.mainContext, user: sample.user)
            prepare()
        }
    }

    @ViewBuilder
    private var content: some View {
        switch screen {
        case .onboardingFlow:
            OnboardingContainerView(onFinished: onClose)

        case .onboardingNotice:
            NotTherapyStepView(onDone: onClose)

        case .onboardingName:
            NameStepView(viewModel: onboarding)

        case .onboardingMood:
            MoodSliderView(
                header: .onboarding(step: 3, total: 8),
                title: "Come stai adesso?",
                value: $moodValue, hasMoved: $hasMovedMood,
                secondaryTitle: nil,
                onContinue: onClose
            )

        case .onboardingTrusted:
            TrustedContactStepView(viewModel: onboarding)

        case .intro:
            FirstTimeIntroView(onDone: onClose)

        case .story:
            MorningStoryView(viewModel: morning, onSubmit: onClose)

        case .moodSlider:
            MoodSliderView(
                value: $moodValue, hasMoved: $hasMovedMood,
                onContinue: onClose, onSkip: onClose
            )

        case .commitment:
            CommitmentView(name: "l'esame", mood: .nonSaprei, valence: 0.5, onAccept: onClose, onAnother: onClose)

        case .appGoalFullDay:
            GoalByAppView(viewModel: morning, isThinking: false, onKeep: onClose, onAnother: onClose)

        case .pauseProposal:
            PauseProposalView(mood: .pesante, valence: 0.2, onAccept: onClose, onDecline: onClose)

        case .graveNews:
            GraveNewsView(onNothing: onClose, onSmallThing: onClose)

        case .support:
            TalkView(user: sample.user, start: .support, onClose: onClose)

        case .eveningSupport:
            TalkView(user: sample.user, start: .support, noGoalToday: false, onClose: onClose)

        case .thinking, .appGoal:
            GoalByAppView(viewModel: morning, isThinking: screen == .thinking,
                          onKeep: onClose, onAnother: morning.proposeAnother)

        case .userGoal, .userGoalAfterRerolls:
            GoalByUserView(viewModel: morning, onKeep: onClose, onPickSuggested: { _ in onClose() })

        case .fullDay:
            FullDayView(mood: .pieno, onAccept: onClose, onRequestAnyway: onClose)

        case .pauseDay:
            PauseDayView(weekdayName: "Domenica", mood: .leggero, onAccept: onClose, onTellHow: onClose)

        case .missedWithShield:
            // «Tienilo» chiude; «Lascia perdere» fa cadere le foglie dell'albero della festa.
            MissedDayView(pending: .init(missedDays: [DebugSampleData.yesterday], canShield: true)) { _, _, usesShield, _ in
                if usesShield { onClose(); return nil }
                return DebugSampleData.lostMomentum
            } onSceneEnd: {
                onClose()
            }

        case .missedNoShield:
            MissedDayView(pending: .init(missedDays: DebugSampleData.lastFiveDays, canShield: false)) { _, _, _, _ in
                DebugSampleData.lostMomentum
            } onSceneEnd: {
                onClose()
            }

        case .lostMomentum:
            LostMomentumView(tree: DebugSampleData.lostMomentum.tree, record: DebugSampleData.lostMomentum.record,
                             dayLabel: "Ieri", onDone: onClose)

        case .lateStart:
            LateStartView(user: sample.user, onPlanTomorrow: onClose, onStartTonight: onClose, onSeeYouTomorrow: onClose)

        case .lateStartTomorrowFree:
            LateStartView(user: DebugSampleData.shared.userFreeTomorrow,
                          onPlanTomorrow: onClose, onStartTonight: onClose, onSeeYouTomorrow: onClose)

        case .tomorrowGoal:
            TomorrowGoalView(user: sample.user, onDone: onClose)

        case .firstDayPause:
            FirstDayPauseView(weekdayName: "Domenica", mood: .leggero, onStart: onClose, onKeepFree: onClose)

        case .eveningFlow:
            EveningCheckInContainerView(user: sample.user, onFinished: onClose)

        case .eveningMood:
            MoodSliderView(
                header: .time,
                title: "Com'è andata oggi?",
                value: $moodValue, hasMoved: $hasMovedMood,
                secondaryTitle: "Stasera lascio stare",
                onContinue: onClose, onSkip: onClose
            )

        case .eveningWords:
            ZStack {
                AppColors.backgroundAlt.ignoresSafeArea()
                CheckInBackground(mood: .pesante, dark: colorScheme == .dark, screen: .evening, variant: "sera")
                EveningWordsView(viewModel: evening)
            }

        case .eveningClosing:
            ZStack {
                AppColors.backgroundAlt.ignoresSafeArea()
                CheckInBackground(mood: .leggero, dark: colorScheme == .dark, screen: .evening, variant: "sera")
                EveningClosingView(name: sample.user.name, onClose: onClose)
            }

        case .home, .homeCommitment, .homePause, .homeGrave, .homeSupport:
            HomeView(user: sample.user)

        case .celebration:
            // Una storia del banco dell'albero fino a un giorno fatto: `-debugTreeStory`, `-debugTreeDay`.
            let shown = DebugSampleData.celebration
            GoalCompletedView(
                goalText: "Scrivi a qualcuno che non senti da tempo.",
                streak: shown.streak,
                mood: shown.mood ?? .leggero,
                week: shown.week,
                tree: shown.tree,
                onClose: onClose
            )

        case .talk:
            TalkConfirmView(onConfirm: onClose, onCancel: onClose)

        case .talkPage:
            TalkView(user: sample.user, onClose: onClose)

        case .talkBreathe:
            TalkView(user: sample.user, start: .breathe, onClose: onClose)

        case .talkMessage:
            TalkView(user: sample.user, start: .message, onClose: onClose)

        case .moment:
            MomentView(user: sample.user) { _ in onClose() }

        case .calendar:
            CalendarView(user: sample.user, onClose: onClose)

        case .settings:
            SettingsView(user: sample.user, onClose: onClose)

        case .settingsTime:
            ReminderTimeView(user: sample.user, kind: .evening, onDone: onClose)

        case .settingsNotTherapy:
            NotTherapySettingView(onDone: onClose)

        case .lockScreen:
            // Solo l'aspetto: qui i codici non vengono controllati.
            DebugLockPreview(onClose: onClose)

        case .lockSettings:
            AppLockSettingView(onDone: onClose)

        case .dataRecovery:
            // Finta: «Riprova» non riesce mai, «Ricomincia» chiude e basta. Il recupero vero si
            // prova con `-debugBrokenStore YES`.
            DataRecoveryView(onRetry: { false }, onStartOver: onClose)
        }
    }

    /// Porta ogni schermata nello stato in cui va guardata.
    private func prepare() {
        switch screen {
        case .thinking, .appGoal, .userGoal:
            morning.debugSample()
        case .userGoalAfterRerolls:
            morning.debugSample()
            morning.debugAskAfterRerolls()
        case .appGoalFullDay:
            morning.proposesForFullDay = true
            morning.debugPropose("Scegli una cosa che oggi può aspettare, e lasciala aspettare.")
        case .eveningWords:
            evening.hasMovedMood = true
            evening.moodValue = 0.2
        case .moodSlider, .eveningMood, .onboardingMood:
            // `-debugMood 0…1` vale anche qui: il cursore parte già spostato.
            let preset = UserDefaults.standard.double(forKey: "debugMood")
            if preset > 0 {
                moodValue = preset
                hasMovedMood = true
            }
        default:
            break
        }
    }
}

/// La schermata del codice senza il blocco vero: qualunque codice la chiude.
private struct DebugLockPreview: View {
    let onClose: () -> Void
    @State private var mistakes = 0

    var body: some View {
        ZStack {
            AppColors.background.ignoresSafeArea()
            VStack(spacing: 40) {
                Text("Scrivi il tuo codice")
                    .font(.app(28, weight: .medium, relativeTo: .title2))
                    .foregroundStyle(AppColors.ink)
                PinPad(mistakes: mistakes, biometryName: "Face ID") { code in
                    if code == "0000" { mistakes += 1 } else { onClose() }
                }
                Text("Prova: 0000 fa tremare, qualunque altro chiude.")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
            }
        }
    }
}

// MARK: - Dati finti

/// Un database in memoria con un utente e una giornata di prova, solo per la galleria.
@MainActor
final class DebugSampleData {
    static let shared = DebugSampleData()

    let container: ModelContainer
    let user: User

    private init() {
        let schema = Schema([User.self, MoodEntry.self, DailyGoal.self,
                             StreakRecord.self, KeywordLog.self, GoalTemplate.self])
        container = try! ModelContainer(
            for: schema,
            configurations: [ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)]
        )
        let context = container.mainContext

        let user = User(creationDate: AppClock.shared.now, authMethod: .local)
        user.initialMood = .leggero
        user.pauseWeekday = 1
        user.name = "Sara"
        user.trustedContactName = "Marta"
        user.trustedContactPhone = "+39 333 123 4567"
        context.insert(user)
        self.user = user

        let today = AppClock.shared.today
        let goal = DailyGoal(userID: user.id, date: today,
                             goalText: "Scrivi a qualcuno che non senti da tempo.",
                             category: nil, generationMode: .direct, templateID: nil)
        context.insert(goal)
        context.insert(MoodEntry(userID: user.id, timestamp: AppClock.shared.now, type: .morningStory,
                                 color: .leggero, freeText: "Ho dormito bene", valence: 0.8))
        // `-debugTreeDay N`: prima di oggi, N−1 giorni della storia «costante» del banco dell'albero
        // (fatto ogni giorno, uno libero a settimana), così la Home ha un albero vero.
        var streak = 7
        let history = UserDefaults.standard.integer(forKey: "debugTreeDay")
        if history > 1 {
            streak = 0
            for back in stride(from: history - 1, through: 1, by: -1) {
                guard let day = Calendar.current.date(byAdding: .day, value: -back, to: today) else { continue }
                let d = history - 1 - back
                let rest = TreeBench.scenarios[0].day(d) == .rest
                let past = DailyGoal(userID: user.id, date: day, goalText: rest ? nil : "Un passo piccolo.",
                                     generationMode: rest ? .pause : .direct)
                context.insert(past)
                guard !rest else { continue }
                let morning = day.addingTimeInterval(8 * 3600)
                past.markCompleted(at: day.addingTimeInterval(18 * 3600))
                context.insert(MoodEntry(userID: user.id, timestamp: morning, type: .morningStory,
                                         color: TreeBench.mood(d), freeText: "Stamattina", valence: 0.6))
                streak += 1
            }
        }
        context.insert(StreakRecord(userID: user.id, currentStreak: streak, longestStreak: max(streak, 12),
                                    weekStartDate: today))
        try? context.save()
    }

    /// Un secondo utente, solo per vedere la scelta della sera quando domani è il giorno libero.
    /// Non viene inserito nel database: la schermata legge solo il profilo.
    lazy var userFreeTomorrow: User = {
        let user = User(creationDate: AppClock.shared.now, authMethod: .local)
        user.initialMood = .pesante
        let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: AppClock.shared.today) ?? AppClock.shared.today
        user.pauseWeekday = Calendar.current.component(.weekday, from: tomorrow)
        return user
    }()

    static var yesterday: Date {
        Calendar.current.date(byAdding: .day, value: -1, to: AppClock.shared.today) ?? AppClock.shared.today
    }

    static var lastFiveDays: [Date] {
        (1...5).reversed().compactMap {
            Calendar.current.date(byAdding: .day, value: -$0, to: AppClock.shared.today)
        }
    }

    /// Com'è la giornata di oggi nei dati finti: le Home dei giorni nuovi della Fase 9.
    enum Today { case goal, commitment, pauseTaken, grave, support }

    func setToday(_ kind: Today) {
        let context = container.mainContext
        let userID = user.id
        let today = AppClock.shared.today
        let goals = (try? context.fetch(FetchDescriptor<DailyGoal>(predicate: #Predicate { $0.userID == userID }))) ?? []
        guard let goal = goals.first(where: { Calendar.current.isDate($0.date, inSameDayAs: today) }) else { return }
        // Ogni volta che si riapre, «Fatto» si può tenere premuto di nuovo (per provare la festa).
        if goal.isCompleted {
            goal.isCompleted = false
            goal.completionTimestamp = nil
            let records = (try? context.fetch(FetchDescriptor<StreakRecord>(predicate: #Predicate { $0.userID == userID }))) ?? []
            records.first.map { $0.currentStreak = max($0.currentStreak - 1, 0) }
        }
        switch kind {
        case .goal:
            goal.goalText = "Scrivi a qualcuno che non senti da tempo."
            goal.generationMode = .direct
            goal.outcome = nil
        case .commitment:
            goal.goalText = CommitmentView.goalText(for: "l'esame")
            goal.generationMode = .direct
            goal.outcome = .commitment
        case .pauseTaken, .grave, .support:
            goal.goalText = nil
            goal.generationMode = .pause
            goal.outcome = kind == .pauseTaken ? .pauseProposed : kind == .grave ? .grave : .support
        }
        try? context.save()
    }

    /// Lo slancio perso, sull'albero della festa (`-debugTreeStory`, `-debugTreeDay`): le sue foglie
    /// cadono. Il record è la serie che si ferma, o di più.
    static var lostMomentum: LostMomentum {
        let shown = celebration
        return LostMomentum(tree: shown.tree, record: max(shown.streak, 23))
    }

    /// La festa del giorno `-debugTreeDay` (60 se non c'è) della storia `-debugTreeStory`.
    static var celebration: TreeGrowthSample.Shown {
        let defaults = UserDefaults.standard
        let day = defaults.integer(forKey: "debugTreeDay") > 0 ? defaults.integer(forKey: "debugTreeDay") : 60
        return TreeGrowthSample.tree(scenario: min(max(defaults.integer(forKey: "debugTreeStory"), 0), 2), days: day)
    }
}
#endif
