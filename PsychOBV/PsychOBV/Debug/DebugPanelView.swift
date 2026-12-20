#if DEBUG
import SwiftUI
import SwiftData

/// Pannello degli strumenti di sviluppo. Grafica di sistema di proposito: non fa parte
/// del design dell'app e non deve sembrarlo.
struct DebugPanelView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    @Query private var users: [User]
    @Query(sort: \DailyGoal.date, order: .reverse) private var goals: [DailyGoal]
    @Query(sort: \MoodEntry.timestamp, order: .reverse) private var entries: [MoodEntry]
    @Query private var streaks: [StreakRecord]

    @Bindable private var settings = DebugSettings.shared
    private let clock = AppClock.shared

    @AppStorage("debug.persona") private var personaRaw = DebugPersona.costante.rawValue
    @AppStorage("debug.days") private var days = 30

    @State private var showsGallery = false
    @State private var showsStoryReader = false
    @State private var showsMemory = false
    @State private var showsEngineBench = false
    @State private var showsTree = false
    @State private var storyReaderText = ""
    @State private var confirmGenerate = false
    @State private var confirmWipe = false
    @State private var notificationPermission = "…"
    @State private var pendingNotifications: [NotificationManager.PendingInfo] = []
    @State private var notificationMessage: String?

    private var persona: DebugPersona { DebugPersona(rawValue: personaRaw) ?? .costante }

    private static let italian = Locale(identifier: "it_IT")
    private static let longDate = Date.FormatStyle.dateTime.weekday(.wide).day().month(.wide).hour().minute().locale(italian)
    private static let shortDate = Date.FormatStyle.dateTime.weekday(.abbreviated).day().month(.abbreviated).locale(italian)

    var body: some View {
        NavigationStack {
            Form {
                timeSection
                personaSection
                todaySection
                midnightSection
                gallerySection
                dataSection
                notificationSection
                historySection
                treeSection
                languageSection
                buttonSection
            }
            .navigationTitle("Strumenti di test")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Chiudi") { dismiss() }
                }
            }
            .sheet(isPresented: $showsGallery) { DebugScreenGallery().appTextScale() }
            .navigationDestination(isPresented: $showsStoryReader) { StoryReaderView(initialText: storyReaderText) }
            .navigationDestination(isPresented: $showsMemory) { MorningMemoryView() }
            .navigationDestination(isPresented: $showsEngineBench) { MorningEngineBenchView() }
            .navigationDestination(isPresented: $showsTree) { TreeBenchView() }
            .onAppear {
                if settings.opensEngineBench {
                    settings.opensEngineBench = false
                    showsEngineBench = true
                }
                if settings.opensTree {
                    settings.opensTree = false
                    showsTree = true
                }
                if settings.opensMemory {
                    settings.opensMemory = false
                    showsMemory = true
                }
                guard let story = settings.storyReaderText else { return }
                settings.storyReaderText = nil
                storyReaderText = story
                showsStoryReader = true
            }
        }
    }

    // MARK: - Tempo

    private var timeSection: some View {
        Section {
            LabeledContent("Data dell'app") {
                Text(clock.now.formatted(Self.longDate))
                    .foregroundStyle(clock.isShifted ? .orange : .secondary)
            }
            if clock.isShifted {
                LabeledContent("Data vera") {
                    Text(Date.now.formatted(Self.longDate))
                        .foregroundStyle(.secondary)
                }
            }

            HStack {
                clockButton("−1 giorno") { clock.shift(days: -1) }
                clockButton("+1 giorno") { clock.shift(days: 1) }
                clockButton("+7 giorni") { clock.shift(days: 7) }
            }
            HStack {
                clockButton("Mattina 8:00") { clock.setTime(hour: 8, minute: 0) }
                clockButton("Sera 21:30") { clock.setTime(hour: 21, minute: 30) }
            }
            Button("Torna all'ora vera") { clock.reset() }
                .disabled(!clock.isShifted)
        } header: {
            Text("Tempo")
        } footer: {
            Text("Sposta solo la data che vede l'app. Le notifiche vere restano sull'orologio del telefono.")
        }
    }

    private func clockButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(title, action: action)
            .buttonStyle(.bordered)
            .frame(maxWidth: .infinity)
    }

    // MARK: - Persona

    private var personaSection: some View {
        Section {
            Picker("Profilo", selection: $personaRaw) {
                ForEach(DebugPersona.allCases) { Text($0.title).tag($0.rawValue) }
            }
            Text(persona.summary)
                .font(.footnote)
                .foregroundStyle(.secondary)

            Stepper("Giorni di storico: \(days)", value: $days, in: 0...120, step: 1)
                .disabled(persona == .nuova)
            HStack {
                ForEach([7, 14, 30, 60], id: \.self) { value in
                    Button("\(value)") { days = value }
                        .buttonStyle(.bordered)
                        .tint(days == value ? .accentColor : .secondary)
                        .frame(maxWidth: .infinity)
                }
            }
            .disabled(persona == .nuova)

            Button("Genera storico", role: .destructive) { confirmGenerate = true }
                .confirmationDialog("Tutti i dati attuali verranno sostituiti.", isPresented: $confirmGenerate, titleVisibility: .visible) {
                    Button("Sostituisci con «\(persona.title)»", role: .destructive) {
                        DebugDataGenerator.generate(persona: persona, days: days, context: modelContext)
                    }
                }
        } header: {
            Text("Persona simulata")
        } footer: {
            Text("Lo storico finisce ieri: oggi resta da fare. Stesso profilo e stessi giorni danno sempre lo stesso storico.")
        }
    }

    // MARK: - Oggi

    private var todaySection: some View {
        Section {
            LabeledContent("Obiettivo di oggi", value: todayDescription)

            Picker("Ramo del check-in", selection: $settings.forcedBranchSelection) {
                Text("Automatico: decide il motore").tag(MorningEngine.ForcedBranch?.none)
                ForEach(MorningEngine.ForcedBranch.allCases) { branch in
                    Text(branch.title).tag(MorningEngine.ForcedBranch?.some(branch))
                }
            }

            Button("Rifai il check-in di oggi") {
                DebugDataGenerator.clearToday(context: modelContext)
            }
            .disabled(users.isEmpty)
        } header: {
            Text("Oggi")
        } footer: {
            Text("Con un ramo forzato, il check-in porta sempre a quella risposta, qualunque cosa si scriva: con l'obiettivo e gli esempi che il motore sceglierebbe per quel racconto. Il perché salvato dice che era forzata.")
        }
    }

    private var todayDescription: String {
        let today = clock.today
        guard let goal = goals.first(where: { $0.date == today }) else { return "da fare" }
        let answer = goal.outcome.map { " · " + $0.debugLabel } ?? ""
        return goal.generationMode.debugLabel + answer + (goal.isCompleted ? " · fatto" : "")
    }

    // MARK: - Dati

    private var dataSection: some View {
        Section("Dati") {
            LabeledContent("Profilo", value: users.isEmpty ? "nessuno (onboarding)" : "presente")
            LabeledContent("Obiettivi", value: "\(goals.count)")
            LabeledContent("Testi", value: "\(entries.count)")
            if let streak = streaks.first {
                LabeledContent("Serie attuale / record", value: "\(streak.currentStreak) / \(streak.longestStreak)")
                LabeledContent("Scudi questa settimana", value: "\(streak.shieldsAvailableThisWeek)")
            }
            Button("Azzera tutto e torna all'onboarding", role: .destructive) { confirmWipe = true }
                .confirmationDialog("Cancellare tutti i dati?", isPresented: $confirmWipe, titleVisibility: .visible) {
                    Button("Azzera tutto", role: .destructive) {
                        DebugDataGenerator.wipeAll(context: modelContext)
                    }
                }
        }
    }

    // MARK: - Notifiche

    private var notificationSection: some View {
        Section {
            LabeledContent("Permesso", value: notificationPermission)

            if pendingNotifications.isEmpty {
                Text("Nessuna notifica programmata").foregroundStyle(.secondary)
            } else {
                ForEach(pendingNotifications.prefix(3)) { item in
                    LabeledContent {
                        Text(item.nextFire.map { $0.formatted(Self.longDate) } ?? "–")
                            .foregroundStyle(.secondary)
                    } label: {
                        Text(item.id.replacingOccurrences(of: "psychobv.", with: ""))
                        Text(item.repeats ? "\(item.body) · ogni giorno" : item.body)
                    }
                    .font(.footnote)
                }
                if pendingNotifications.count > 3 {
                    Text("… e altre \(pendingNotifications.count - 3)").font(.footnote).foregroundStyle(.secondary)
                }
            }

            Button("Mattina vera fra un minuto circa") {
                let at = NotificationManager.scheduleRealMorningSoon()
                notificationMessage = "Programmata per le \(at.formatted(date: .omitted, time: .shortened)). Torna alla schermata Home del telefono per vederla."
                Task { await refreshNotifications() }
            }
            Button("Anteprima fra 5 secondi") {
                NotificationManager.scheduleMorningPreview(inSeconds: 5)
                notificationMessage = "Anteprima fra 5 secondi. Con l'app aperta iOS non la mostra: esci subito."
                Task { await refreshNotifications() }
            }
            Button("Ripristina l'orario scelto") {
                if let user = users.first {
                    NotificationManager.scheduleMorning(hour: user.reminderMorningHour, minute: user.reminderMorningMinute)
                    notificationMessage = "Mattina riportata alle \(String(format: "%02d:%02d", user.reminderMorningHour, user.reminderMorningMinute))."
                }
                Task { await refreshNotifications() }
            }
            .disabled(users.isEmpty)
            Button("Aggiorna") { Task { await refreshNotifications() } }

            if let notificationMessage {
                Text(notificationMessage).font(.footnote).foregroundStyle(.orange)
            }
        } header: {
            Text("Notifiche")
        } footer: {
            Text("Le notifiche seguono l'orologio vero del telefono, non la data spostata. «Mattina vera» usa lo stesso codice e lo stesso orario giornaliero dell'app; riaprire l'app rimette l'orario scelto.")
        }
        .task { await refreshNotifications() }
    }

    private func refreshNotifications() async {
        notificationPermission = await NotificationManager.authorizationDescription()
        pendingNotifications = await NotificationManager.pending()
    }

    // MARK: - Storico

    private var historySection: some View {
        Section {
            if users.isEmpty {
                Text("Nessun dato").foregroundStyle(.secondary)
            } else {
                ForEach(recentDays, id: \.self) { day in
                    historyRow(day)
                }
            }
        } header: {
            Text("Ultimi 21 giorni")
        } footer: {
            Text("mattina → sera. «saltato» = nessuna risposta quel giorno.")
        }
    }

    private var recentDays: [Date] {
        let calendar = Calendar.current
        return (0..<21).compactMap { calendar.date(byAdding: .day, value: -$0, to: clock.today) }
    }

    private func historyRow(_ day: Date) -> some View {
        let calendar = Calendar.current
        let goal = goals.first { $0.date == day }
        let dayEntries = entries.filter { calendar.isDate($0.timestamp, inSameDayAs: day) }
        let morning = dayEntries.first { $0.type == .morningStory }?.color
        let evening = dayEntries.first { $0.type == .eveningReflection }?.color
        let shieldNextDay = entries.contains {
            $0.type == .shieldReason
                && calendar.isDate($0.timestamp, inSameDayAs: calendar.date(byAdding: .day, value: 1, to: day) ?? day)
        }

        let status: String
        if let goal {
            status = goal.generationMode.debugLabel + (goal.isCompleted ? " ✓" : "")
        } else if shieldNextDay {
            status = "saltato · scudo"
        } else if day == clock.today {
            status = "oggi"
        } else {
            status = "saltato"
        }

        return HStack {
            Text(day.formatted(Self.shortDate))
                .frame(width: 110, alignment: .leading)
            Text(status)
                .foregroundStyle(goal == nil ? .secondary : .primary)
            Spacer()
            Text([morning, evening].map { $0?.debugLabel ?? "–" }.joined(separator: " → "))
                .foregroundStyle(.secondary)
        }
        .font(.footnote.monospacedDigit())
    }

    // MARK: - Pulsante

    /// Entrare in una schermata qualsiasi senza rifare tutto il giro.
    /// Per provare il cambio di giorno senza aspettarlo: sposta l'orologio di un giorno e manda
    /// l'avviso a cui l'app ricalcola il giorno. Il giorno dell'app cambia alle 4 (#33).
    private var midnightSection: some View {
        Section {
            Button("Fai scattare il cambio di giorno") {
                clock.shift(days: 1)
                NotificationCenter.default.post(name: .NSCalendarDayChanged, object: nil)
                dismiss()
            }
        } footer: {
            Text("Come se arrivassero le 4 di mattina con l'app aperta (è lì che per l'app cambia "
                 + "il giorno): la giornata chiusa viene valutata e le schermate si rifanno.")
        }
    }

    private var gallerySection: some View {
        Section {
            Button("Apri una schermata…") { showsGallery = true }
        } footer: {
            Text("Check-in, sera, feste, giorno saltato. Lavorano su dati finti in memoria: "
                 + "non toccano i dati veri.")
        }
    }

    private var treeSection: some View {
        Section {
            NavigationLink("L'albero: crescita e banco di prova") { TreeBenchView() }
        } header: {
            Text("L'albero")
        } footer: {
            Text("Issue #8. Tre storie finte da far crescere giorno per giorno, e il banco che controlla due anni di crescita: niente che si sposta, foglie e boccioli che cadono quando la serie riparte, i due lati in equilibrio, stessa storia stesso albero.")
        }
    }

    private var languageSection: some View {
        Section {
            NavigationLink("Cosa ho capito: il lettore del racconto") { StoryReaderView() }
            NavigationLink("Cosa ricordo: la memoria") { MorningMemoryView() }
            NavigationLink("Le mattine di prova: il motore") { MorningEngineBenchView() }
            NavigationLink("Prova degli strumenti della lingua") { LanguageProbeView() }
            NavigationLink("La rete di sicurezza: le parole di rischio") { SafetyBenchView() }
        } header: {
            Text("Motore del mattino")
        } footer: {
            Text("Fase 9. Il lettore (passo 4): scrivi un racconto e vedi cosa ne capisce, e cosa risponderebbe il motore. La memoria (passo 5): cosa ricorda delle ultime due settimane di questo telefono, o della persona finta generata qui sopra. Il motore (passo 6): le 44 mattine della tabella, rifatte da solo. Ognuno con il suo banco di prova. La prova degli strumenti (passo 2): cosa sa fare questo telefono con l'italiano senza rete. La rete di sicurezza (Fase 10): prova una frase, e il banco delle frasi e delle schermate che devono portare al supporto.")
        }
    }

    private var buttonSection: some View {
        Section {
            Toggle("Nascondi il pulsante laterale", isOn: $settings.isButtonHidden)
        } footer: {
            Text("Da nascosto, il pannello si apre scuotendo il telefono (nel simulatore: Device › Shake).")
        }
    }
}
#endif
