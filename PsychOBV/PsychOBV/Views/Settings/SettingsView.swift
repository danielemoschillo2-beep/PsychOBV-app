import SwiftUI
import SwiftData
import UserNotifications

/// 8a — le impostazioni. Si aprono dalla rotellina in Home.
///
/// Tre gruppi come nel design: quando l'app scrive, chi chiamare se non va, dove stanno i
/// dati. Dal 5 ottobre 2026 un quarto, «Quest'app», con «Cosa non è»: non sostituisce una
/// terapia (lo stesso testo della prima schermata dell'onboarding). **Nessun interruttore** per spegnere le notifiche: gli orari ci sono e si
/// spostano. L'unica che si spegne è «Durante il giorno» (issue #37), con «Non ricordarmelo»
/// nella sua pagina: non un interruttore, un tasto come gli altri. «Cancella tutto» è una voce normale della lista, non nascosta in fondo con un
/// avviso rosso.
struct SettingsView: View {
    let user: User
    let onClose: () -> Void

    @Environment(\.modelContext) private var modelContext
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    /// Le notifiche sono state negate nelle impostazioni dell'iPhone: gli orari ci sono, ma non
    /// arriva niente. Si ricontrolla tornando nell'app (magari le si è appena riaccese).
    @State private var notificationsOff = false

    @State private var path: [Page] = []
    @State private var export: ExportFile?
    @State private var exportFailed = false
    @State private var confirmErase = false

    enum Page: Hashable {
        case name, morningTime, eveningTime, dayTime, pauseDay, trustedContact, message, whereData, appLock, notTherapy
    }

    var body: some View {
        NavigationStack(path: $path) {
            list
                .toolbar(.hidden, for: .navigationBar)
                .navigationDestination(for: Page.self) { page in
                    destination(page)
                        .toolbar(.hidden, for: .navigationBar)
                }
        }
        .sheet(item: $export, onDismiss: DataExport.removeFiles) { file in
            ShareSheet(items: [file.url])
                .presentationDetents([.medium, .large])
        }
        .task { await checkNotifications() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await checkNotifications() } }
        }
        .alert("Non sono riuscito a preparare il file.", isPresented: $exportFailed) {
            Button("Va bene", role: .cancel) {}
        } message: {
            Text("Riprova tra un momento.")
        }
    }

    // MARK: - 8a

    private var list: some View {
        ZStack(alignment: .top) {
            AppColors.background.ignoresSafeArea()

            // L'unica macchia del design, in basso a sinistra: un colore neutro, non un umore.
            MoodBlobBackground(
                blobs: [.settingsBlob(dark: colorScheme == .dark)],
                blendMode: colorScheme == .dark ? .screen : .multiply
            )

            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Impostazioni")
                        .font(.app(34, weight: .medium, relativeTo: .largeTitle))
                        .tracking(-1.4)
                        .foregroundStyle(AppColors.ink)
                    Spacer()
                    Button("Chiudi", action: onClose)
                        .font(.app(15))
                        .foregroundStyle(AppColors.smallText(0.6))
                }
                .padding(.top, 16)
                .padding(.bottom, 20)

                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 32) {
                        group("Tu") {
                            row("Il tuo nome", value: user.name ?? "Non detto", page: .name, last: true)
                        }

                        group("Quando te lo ricordo") {
                            row("La mattina", value: clock(user.reminderMorningHour, user.reminderMorningMinute),
                                page: .morningTime)
                            row("La sera", value: clock(user.reminderEveningHour, user.reminderEveningMinute),
                                page: .eveningTime)
                            row("Durante il giorno",
                                value: user.reminderDayEnabled ? clock(user.reminderDayHour, user.reminderDayMinute) : "Spento",
                                page: .dayTime)
                            row("Giorno di pausa", value: pauseDayName, page: .pauseDay, last: !notificationsOff)
                            if notificationsOff {
                                notificationsOffRow
                            }
                        }

                        group("Se non sto bene") {
                            row("Persona di fiducia", value: user.trustedContactName ?? "Nessuno",
                                page: .trustedContact)
                            row("Messaggio pronto", value: user.presetMessage == nil ? "Da scrivere" : "Scritto",
                                page: .message, last: true)
                        }

                        group("I tuoi dati") {
                            row("Dove stanno", value: "Su questo telefono", page: .whereData)
                            row("Blocco dell'app", value: lockValue, page: .appLock)
                            actionRow("Esporta tutto", action: exportAll)
                            actionRow("Cancella tutto", last: true) { confirmErase = true }
                                .confirmationDialog("Cancellare tutti i tuoi dati?", isPresented: $confirmErase,
                                                    titleVisibility: .visible) {
                                    Button("Cancella tutto", role: .destructive, action: eraseAll)
                                } message: {
                                    Text("Profilo, giorni, parole e pensieri spariscono da questo telefono. Non si può tornare indietro.")
                                }
                        }

                        group("Quest'app") {
                            row("Cosa non è", value: "", page: .notTherapy, last: true)
                        }
                    }
                    .padding(.bottom, 44)
                }
                // Sfumatura in fondo (54px nel design): la lista sfuma, non si taglia.
                .mask {
                    LinearGradient(stops: [.init(color: .black, location: 0.9),
                                           .init(color: .clear, location: 1)],
                                   startPoint: .top, endPoint: .bottom)
                }
            }
            .padding(.horizontal, AppSpacing.screenHorizontal)
        }
    }

    private func group<Rows: View>(_ title: String, @ViewBuilder rows: () -> Rows) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .textCase(.uppercase)
                .font(.app(11, weight: .medium))
                .tracking(1.1)
                .foregroundStyle(AppColors.smallText(0.42))
            VStack(spacing: 0) { rows() }
        }
    }

    private func row(_ title: String, value: String, page: Page, last: Bool = false) -> some View {
        Button {
            Haptics.soft()
            path.append(page)
        } label: {
            rowLabel(title, value: value, last: last)
        }
        .buttonStyle(.plain)
    }

    private func actionRow(_ title: String, last: Bool = false, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.soft()
            action()
        } label: {
            rowLabel(title, value: "", last: last)
        }
        .buttonStyle(.plain)
    }

    /// Con il testo grande il valore non sta accanto al nome e verrebbe tagliato: va sotto.
    private func rowLabel(_ title: String, value: String, last: Bool) -> some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
            : AnyLayout(HStackLayout(spacing: 16))
        return layout {
            Text(title)
                .font(.app(19))
                .foregroundStyle(AppColors.ink)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(value)
                .font(.app(19))
                .foregroundStyle(AppColors.secondaryText(0.5))
                .fixedSize(horizontal: false, vertical: true)
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
        }
        .padding(.vertical, 19)
        .padding(.horizontal, 2)
        .contentShape(Rectangle())
        .overlay(alignment: .bottom) {
            if !last {
                Rectangle().fill(AppColors.ink.opacity(0.08)).frame(height: 1)
            }
        }
    }

    // MARK: - Pagine

    @ViewBuilder
    private func destination(_ page: Page) -> some View {
        switch page {
        case .name:
            NameSettingView(user: user) { pop() }
        case .morningTime:
            ReminderTimeView(user: user, kind: .morning) { pop() }
        case .eveningTime:
            ReminderTimeView(user: user, kind: .evening) { pop() }
        case .dayTime:
            ReminderTimeView(user: user, kind: .day) { pop() }
        case .pauseDay:
            PauseDaySettingView(user: user) { pop() }
        case .trustedContact:
            TrustedContactSettingView(user: user) { pop() }
        case .message:
            PresetMessageSettingView(user: user) { pop() }
        case .whereData:
            WhereDataView { pop() }
        case .appLock:
            AppLockSettingView { pop() }
        case .notTherapy:
            NotTherapySettingView { pop() }
        }
    }

    // MARK: - Azioni

    /// Torna alla lista. Con il gesto dal bordo (#26) la pagina può chiudersi già da sola: senza
    /// il controllo, il secondo ritorno farebbe chiudere l'app.
    private func pop() {
        guard !path.isEmpty else { return }
        path.removeLast()
    }

    private func exportAll() {
        do {
            export = ExportFile(url: try DataExport.makeFile(user: user, context: modelContext))
        } catch {
            exportFailed = true
        }
    }

    /// Dopo la cancellazione non c'è più un profilo: l'app torna da sola all'onboarding.
    /// Prima si chiudono le impostazioni, poi si cancella: questa schermata legge il profilo, e
    /// leggere un profilo appena cancellato farebbe chiudere l'app.
    private func eraseAll() {
        let context = modelContext
        onClose()
        Task {
            try? await Task.sleep(for: .milliseconds(600))
            DataReset.eraseEverything(context: context)
        }
    }

    // MARK: - Notifiche spente

    /// Una riga discreta, non un allarme: dice cosa succede e porta dove si rimedia.
    private var notificationsOffRow: some View {
        Button {
            Haptics.soft()
            if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                Text("Le notifiche sono spente")
                    .font(.app(17))
                    .foregroundStyle(AppColors.secondaryText(0.8))
                Text("Sono spente nelle impostazioni dell'iPhone, quindi non ti arriva niente. Tocca qui per riaccenderle.")
                    .font(.app(14, relativeTo: .footnote))
                    .foregroundStyle(AppColors.smallText(0.5))
                    .fixedSize(horizontal: false, vertical: true)
                    .multilineTextAlignment(.leading)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 16)
            .padding(.horizontal, 2)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func checkNotifications() async {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        notificationsOff = settings.authorizationStatus == .denied
    }

    // MARK: - Valori

    private var lockValue: String {
        let lock = AppLock.shared
        guard lock.isEnabled else { return "Spento" }
        if lock.usesBiometrics, let name = AppLock.biometryName { return "Codice e \(name)" }
        return "Codice"
    }

    private var pauseDayName: String {
        user.pauseWeekday.flatMap { Weekday(calendarWeekday: $0) }?.title ?? "Nessuno"
    }

    private func clock(_ hour: Int, _ minute: Int) -> String {
        String(format: "%02d:%02d", hour, minute)
    }

    struct ExportFile: Identifiable {
        let url: URL
        var id: URL { url }
    }
}

/// Il menu di condivisione di iOS: da qui la persona salva il file o lo manda a chi vuole.
struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
