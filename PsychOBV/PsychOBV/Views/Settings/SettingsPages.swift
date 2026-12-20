import SwiftUI
import SwiftData

// Le pagine che si aprono dalle impostazioni (8a). Tutte con lo stesso impianto di 8b:
// freccia e nome della voce in alto, la domanda, il contenuto, una riga di spiegazione e «Va bene».

/// L'impianto comune delle pagine delle impostazioni, preso da 8b.
struct SettingsPage<Content: View>: View {
    let label: String
    let title: String
    var note: String? = nil
    var primaryTitle: String = "Va bene"
    var primaryEnabled: Bool = true
    let onBack: () -> Void
    var onPrimary: (() -> Void)? = nil
    var secondaryTitle: String? = nil
    var onSecondary: (() -> Void)? = nil
    @ViewBuilder let content: Content

    var body: some View {
        ZStack {
            AppColors.background.ignoresSafeArea()

            VStack(alignment: .leading, spacing: 0) {
                Button(action: onBack) {
                    HStack(spacing: 14) {
                        Text("←")
                            .font(.app(26, weight: .light))
                            .foregroundStyle(AppColors.softText(0.45))
                        Text(label)
                            .textCase(.uppercase)
                            .font(.app(11, weight: .medium))
                            .tracking(1.1)
                            .foregroundStyle(AppColors.smallText(0.42))
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Indietro")
                .padding(.top, 16)
                .padding(.bottom, 32)

                Text(title)
                    .font(.app(30, weight: .medium, relativeTo: .title))
                    .tracking(-1.1)
                    .foregroundStyle(AppColors.ink)
                    .fixedSize(horizontal: false, vertical: true)

                content
                    .frame(maxHeight: .infinity)

                VStack(alignment: .leading, spacing: 14) {
                    if let note {
                        Text(note)
                            .font(.app(15, relativeTo: .footnote))
                            .foregroundStyle(AppColors.smallText(0.5))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if let onPrimary {
                        PrimaryButton(title: primaryTitle, isOn: primaryEnabled, action: onPrimary)
                            .disabled(!primaryEnabled)
                    }
                    if let secondaryTitle, let onSecondary {
                        SecondaryTextButton(title: secondaryTitle, action: onSecondary)
                    }
                }
            }
            .padding(.horizontal, AppSpacing.screenHorizontal)
            .padding(.bottom, 40)
        }
        // La freccia in alto a sinistra e il dito che scorre da sinistra fanno la stessa cosa (#26).
        .swipeBack(onBack)
    }
}

// MARK: - 8b — spostare un orario

/// Quale promemoria. Lo usano le impostazioni (8b) e l'onboarding («Quando ti scrivo?»).
enum ReminderKind: Hashable, Identifiable {
    /// `day`: il promemoria dell'obiettivo durante il giorno (issue #37).
    case morning, evening, day

    var id: Self { self }

    var label: String {
        switch self {
        case .morning: "La mattina"
        case .evening: "La sera"
        case .day: "Durante il giorno"
        }
    }

    var question: String {
        switch self {
        case .morning: "A che ora ti scrivo, la mattina?"
        case .evening: "A che ora ti chiedo com'è andata?"
        case .day: "A che ora ti ricordo l'obiettivo?"
        }
    }

    /// La riga sotto la ruota.
    var note: String {
        switch self {
        case .morning, .evening: "Una notifica sola, e non torna se non rispondi."
        case .day: "Se c'è una cosa da fare e non l'hai ancora fatta, te la ricordo una volta. Di solito a quest'ora; prima o dopo se è una cosa da mattina o da sera."
        }
    }

    /// Ogni mezz'ora, come nel design. La mattina dalle 5 alle 11:30, la sera dalle 18 alle
    /// 23:30, durante il giorno dalle 10 alle 19. Se l'orario di partenza non è fra questi (per
    /// esempio 7:45), si aggiunge.
    func choices(including start: Int) -> [Int] {
        let range = switch self {
        case .morning: stride(from: 5 * 60, through: 11 * 60 + 30, by: 30)
        case .evening: stride(from: 18 * 60, through: 23 * 60 + 30, by: 30)
        case .day: stride(from: 10 * 60, through: 19 * 60, by: 30)
        }
        return Set(Array(range) + [start]).sorted()
    }
}

/// La pagina di 8b: la domanda, la ruota degli orari, «Va bene». Non salva niente da sola:
/// chi la usa decide cosa fare dell'orario scelto.
struct ReminderTimePage: View {
    let kind: ReminderKind
    @Binding var minutes: Int
    let onBack: () -> Void
    let onConfirm: () -> Void
    /// Solo «Durante il giorno», quando è acceso: «Non ricordarmelo» lo spegne (issue #37).
    var onTurnOff: (() -> Void)? = nil
    /// Solo «Durante il giorno», quando è spento: il tasto dice «Ricordamelo» e lo riaccende.
    var isOff = false

    /// Gli orari si calcolano una volta, dall'orario di partenza: se si ricalcolassero a ogni
    /// scorrimento, un orario fuori dalla mezz'ora (7:45) sparirebbe dalla lista appena lasciato
    /// e la ruota salterebbe di una riga.
    @State private var choices: [Int]

    init(kind: ReminderKind, minutes: Binding<Int>, onBack: @escaping () -> Void, onConfirm: @escaping () -> Void,
         onTurnOff: (() -> Void)? = nil, isOff: Bool = false) {
        self.kind = kind
        _minutes = minutes
        self.onBack = onBack
        self.onConfirm = onConfirm
        self.onTurnOff = onTurnOff
        self.isOff = isOff
        _choices = State(initialValue: kind.choices(including: minutes.wrappedValue))
    }

    var body: some View {
        SettingsPage(
            label: kind.label,
            title: kind.question,
            note: kind.note,
            primaryTitle: isOff ? "Ricordamelo" : "Va bene",
            onBack: onBack,
            onPrimary: onConfirm,
            secondaryTitle: onTurnOff == nil ? nil : "Non ricordarmelo",
            onSecondary: onTurnOff
        ) {
            TimeWheel(minutes: $minutes, choices: choices)
                .padding(.vertical, 24)
        }
    }
}

/// 8b dalle impostazioni: salva sul profilo e riprogramma subito i promemoria.
struct ReminderTimeView: View {
    typealias Kind = ReminderKind

    let user: User
    let kind: Kind
    let onDone: () -> Void

    @Environment(\.modelContext) private var modelContext
    @State private var minutes: Int

    init(user: User, kind: Kind, onDone: @escaping () -> Void) {
        self.user = user
        self.kind = kind
        self.onDone = onDone
        let current = switch kind {
        case .morning: user.reminderMorningHour * 60 + user.reminderMorningMinute
        case .evening: user.reminderEveningHour * 60 + user.reminderEveningMinute
        case .day: user.reminderDayHour * 60 + user.reminderDayMinute
        }
        _minutes = State(initialValue: current)
    }

    var body: some View {
        ReminderTimePage(kind: kind, minutes: $minutes, onBack: onDone, onConfirm: save, onTurnOff: turnOffAction,
                         isOff: kind == .day && !user.reminderDayEnabled)
    }

    /// «Non ricordarmelo» c'è solo per «Durante il giorno», e solo quando è acceso.
    private var turnOffAction: (() -> Void)? {
        guard kind == .day, user.reminderDayEnabled else { return nil }
        return turnOff
    }

    private func save() {
        Haptics.soft()
        switch kind {
        case .morning:
            user.reminderMorningHour = minutes / 60
            user.reminderMorningMinute = minutes % 60
        case .evening:
            user.reminderEveningHour = minutes / 60
            user.reminderEveningMinute = minutes % 60
        case .day:
            user.reminderDayHour = minutes / 60
            user.reminderDayMinute = minutes % 60
            user.reminderDayEnabled = true
        }
        try? modelContext.save()
        NotificationManager.reschedule(for: user, context: modelContext)
        onDone()
    }

    private func turnOff() {
        Haptics.soft()
        user.reminderDayEnabled = false
        try? modelContext.save()
        NotificationManager.reschedule(for: user, context: modelContext)
        onDone()
    }
}

/// La lista verticale degli orari di 8b: quello scelto al centro, su carta, e i vicini che
/// sfumano man mano che si allontanano. Si trascina col dito (o si tocca un orario vicino) e si
/// ferma sempre su un orario, con un «tic» a ogni passaggio.
///
/// Non è una lista a scorrimento di iOS: con quella la posizione di partenza non era affidabile
/// (si apriva su un orario diverso da quello salvato e lo cambiava da sola). Qui la colonna è
/// spostata a mano, quindi parte sempre esattamente dall'orario salvato.
struct TimeWheel: View {
    @Binding var minutes: Int
    let choices: [Int]

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var index: Int
    /// Quanto il dito ha spostato la colonna, durante il trascinamento.
    @State private var drag: CGFloat = 0
    /// Quanto il dito aveva già percorso quando il trascinamento è stato riconosciuto: si
    /// sottrae, altrimenti la colonna recupera quei punti in un colpo e si sente uno scatto (#23).
    @State private var dragOrigin: CGFloat?
    /// L'orario che passa sotto la carta mentre si trascina: a ogni cambio, un «tic».
    @State private var passing: Int

    private let rowHeight: CGFloat = 50

    init(minutes: Binding<Int>, choices: [Int]) {
        _minutes = minutes
        self.choices = choices
        let start = choices.firstIndex(of: minutes.wrappedValue) ?? 0
        _index = State(initialValue: start)
        _passing = State(initialValue: start)
    }

    var body: some View {
        GeometryReader { geo in
            let center = geo.size.height / 2
            ZStack {
                // La carta dell'orario scelto, ferma al centro.
                RoundedRectangle(cornerRadius: 16)
                    .fill(AppColors.surface(0.85))
                    .shadow(color: .black.opacity(colorScheme == .dark ? 0.45 : 0.05), radius: 7, y: 1)
                    .frame(height: rowHeight + 8)
                    .position(x: geo.size.width / 2, y: center)

                ForEach(Array(choices.enumerated()), id: \.offset) { i, value in
                    let y = center + (CGFloat(i - index)) * rowHeight + drag
                    let distance = abs(y - center) / rowHeight
                    if distance < 5 {
                        Text(Self.label(value))
                            .font(.app(30, weight: .medium))
                            .tracking(-0.6)
                            .monospacedDigit()
                            .foregroundStyle(AppColors.ink)
                            // La scelta è piena e grande, i vicini più piccoli (19 contro 30 nel
                            // design) e via via più tenui.
                            .scaleEffect(1 - min(distance, 1) * 0.37)
                            .opacity(distance < 1 ? 1 - distance * 0.55 : max(0.45 - (distance - 1) * 0.15, 0.08))
                            .frame(width: geo.size.width, height: rowHeight)
                            .contentShape(Rectangle())
                            .onTapGesture { select(i) }
                            .position(x: geo.size.width / 2, y: y)
                    }
                }
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 4)
                    .onChanged { value in
                        let origin = dragOrigin ?? value.translation.height
                        if dragOrigin == nil { dragOrigin = origin }
                        drag = value.translation.height - origin
                        let now = clamp(index - Int((drag / rowHeight).rounded()))
                        if now != passing { passing = now }
                    }
                    .onEnded { value in
                        // Un lancio porta più lontano, come una ruota vera. Ma solo un lancio: se
                        // il dito rallenta e si ferma, la colonna si posa sull'orario che sta
                        // sotto la carta, senza scivolare oltre (#23).
                        let origin = dragOrigin ?? 0
                        dragOrigin = nil
                        let coast = value.predictedEndTranslation.height - value.translation.height
                        let isFling = abs(coast) > rowHeight * 1.5
                        let travel = value.translation.height - origin + (isFling ? coast * 0.4 : 0)
                        let target = clamp(index - Int((travel / rowHeight).rounded()))
                        withAnimation(reduceMotion ? nil : .spring(response: 0.35, dampingFraction: 0.85)) {
                            index = target
                            drag = 0
                        }
                        passing = target
                        minutes = choices[target]
                    }
            )
            .clipped()
        }
        .sensoryFeedback(.selection, trigger: passing)
        .accessibilityElement()
        .accessibilityLabel("Orario")
        .accessibilityValue(Self.label(minutes))
        .accessibilityAdjustableAction { direction in
            select(direction == .increment ? index + 1 : index - 1)
        }
    }

    private func clamp(_ i: Int) -> Int { min(max(i, 0), choices.count - 1) }

    private func select(_ i: Int) {
        let target = clamp(i)
        withAnimation(reduceMotion ? nil : .spring(response: 0.35, dampingFraction: 0.85)) { index = target }
        passing = target
        minutes = choices[target]
    }

    static func label(_ minutes: Int) -> String {
        String(format: "%02d:%02d", minutes / 60, minutes % 60)
    }
}

// MARK: - Giorno di pausa

struct PauseDaySettingView: View {
    let user: User
    let onDone: () -> Void

    @Environment(\.modelContext) private var modelContext
    @State private var day: Weekday?

    init(user: User, onDone: @escaping () -> Void) {
        self.user = user
        self.onDone = onDone
        _day = State(initialValue: user.pauseWeekday.flatMap { Weekday(calendarWeekday: $0) })
    }

    var body: some View {
        SettingsPage(
            label: "Giorno di pausa",
            title: "Che giorno ti tieni libero?",
            note: "Vale dalla prossima volta che arriva quel giorno. Oggi resta com'è.",
            primaryEnabled: day != nil,
            onBack: onDone,
            onPrimary: save,
            // «Oppure si toglie il giorno» (design, 8): nessun giorno libero, ogni giorno ha il
            // suo obiettivo. Si torna indietro scegliendo di nuovo un giorno.
            secondaryTitle: user.pauseWeekday == nil ? nil : "Nessun giorno libero",
            onSecondary: removePause
        ) {
            WeekdayPicker(selection: $day)
                .padding(.top, 36)
                .frame(maxHeight: .infinity, alignment: .top)
        }
    }

    private func save() {
        Haptics.soft()
        user.pauseWeekday = day?.calendarWeekday
        try? modelContext.save()
        onDone()
    }

    private func removePause() {
        Haptics.soft()
        user.pauseWeekday = nil
        try? modelContext.save()
        onDone()
    }
}

// MARK: - Persona di fiducia

// MARK: - Il tuo nome

/// Il nome dei saluti (passo 6): si scrive, si cambia o si toglie. Se il messaggio pronto è ancora
/// quello proposto dall'app, cambia col nome; se la persona l'ha riscritto, resta il suo.
struct NameSettingView: View {
    let user: User
    let onDone: () -> Void

    @Environment(\.modelContext) private var modelContext
    @State private var name: String
    @State private var confirmBack = false
    @FocusState private var focused: Bool

    init(user: User, onDone: @escaping () -> Void) {
        self.user = user
        self.onDone = onDone
        _name = State(initialValue: user.name ?? "")
    }

    var body: some View {
        SettingsPage(
            label: "Il tuo nome",
            title: "Come vuoi che ti chiami?",
            note: "Va bene anche un soprannome. Lo uso per salutarti la mattina e la sera, e nel messaggio pronto. Resta solo sul telefono.",
            primaryEnabled: name.hasWrittenText,
            onBack: { hasChanges ? (confirmBack = true) : onDone() },
            onPrimary: { save(name) },
            secondaryTitle: user.name == nil ? nil : "Non usare il mio nome",
            onSecondary: { save(nil) }
        ) {
            TextField("Il tuo nome", text: $name)
                .font(.app(20, weight: .medium))
                .textContentType(.givenName)
                .textInputAutocapitalization(.words)
                .autocorrectionDisabled()
                .focused($focused)
                .onChange(of: name) { _, text in
                    if text.count > NameStepView.maxLength { name = String(text.prefix(NameStepView.maxLength)) }
                }
                .padding(20)
                .background(AppColors.ink.opacity(0.03))
                .clipShape(RoundedRectangle(cornerRadius: AppSpacing.cardRadius))
                .padding(.top, 28)
                .frame(maxHeight: .infinity, alignment: .top)
        }
        .confirmDiscard(
            isPresented: $confirmBack,
            title: "Esci senza salvare?",
            message: "Le modifiche non verranno salvate.",
            discardTitle: "Esci",
            keepTitle: "Continua a modificare",
            onDiscard: onDone
        )
    }

    private var hasChanges: Bool {
        name.trimmingCharacters(in: .whitespacesAndNewlines) != (user.name ?? "")
    }

    private func save(_ newName: String?) {
        Haptics.soft()
        let suggestedBefore = PresetMessage.suggested(to: user.trustedContactName, from: user.name)
        user.name = newName
        if user.presetMessage == suggestedBefore {
            user.presetMessage = PresetMessage.suggested(to: user.trustedContactName, from: user.name)
        }
        try? modelContext.save()
        onDone()
    }
}

struct TrustedContactSettingView: View {
    let user: User
    let onDone: () -> Void

    @Environment(\.modelContext) private var modelContext
    @State private var name: String
    @State private var relation: String
    @State private var phone: String
    @State private var confirmBack = false
    @FocusState private var focused: Field?

    private enum Field { case name, relation }

    init(user: User, onDone: @escaping () -> Void) {
        self.user = user
        self.onDone = onDone
        _name = State(initialValue: user.trustedContactName ?? "")
        _relation = State(initialValue: user.trustedContactRelation ?? "")
        _phone = State(initialValue: user.trustedContactPhone ?? "")
    }

    var body: some View {
        SettingsPage(
            label: "Persona di fiducia",
            title: "Chi vuoi accanto, se una giornata va male?",
            note: note,
            primaryEnabled: !trimmed(name).isEmpty,
            onBack: { hasChanges ? (confirmBack = true) : onDone() },
            onPrimary: save,
            secondaryTitle: user.trustedContactName == nil ? nil : "Non voglio nessuno",
            onSecondary: remove
        ) {
            VStack(spacing: 14) {
                TextField("Nome", text: $name)
                    .font(.app(20, weight: .medium))
                    .focused($focused, equals: .name)
                Divider().opacity(0.3)
                TextField("Chi è per te (es. sorella, amico)", text: $relation)
                    .font(.app(16))
                    .focused($focused, equals: .relation)
                Divider().opacity(0.3)
                TrustedPhoneRow(name: $name, phone: $phone)
            }
            .padding(20)
            .background(AppColors.ink.opacity(0.03))
            .clipShape(RoundedRectangle(cornerRadius: AppSpacing.cardRadius))
            .padding(.top, 28)
            .frame(maxHeight: .infinity, alignment: .top)
        }
        .confirmDiscard(
            isPresented: $confirmBack,
            title: "Esci senza salvare?",
            message: "Le modifiche non verranno salvate.",
            discardTitle: "Esci",
            keepTitle: "Continua a modificare",
            onDiscard: onDone
        )
    }

    private func trimmed(_ text: String) -> String { text.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// Col nome, e non «le»: la persona di fiducia può essere chiunque.
    private var note: String {
        let who = trimmed(name).isEmpty ? "Dall'app non arriva niente a nessuno." : "A \(trimmed(name)) non arriva niente dall'app."
        return who + " Serve solo se un giorno vuoi mandare un messaggio da qui."
    }

    /// Qualcosa è cambiato rispetto a quello salvato: uscendo con la freccia si chiede (issue #20).
    private var hasChanges: Bool {
        trimmed(name) != (user.trustedContactName ?? "") || trimmed(relation) != (user.trustedContactRelation ?? "")
            || phone != (user.trustedContactPhone ?? "")
    }

    private func save() {
        Haptics.soft()
        user.trustedContactName = trimmed(name)
        user.trustedContactRelation = trimmed(relation).isEmpty ? nil : trimmed(relation)
        user.trustedContactPhone = phone.isEmpty ? nil : phone
        try? modelContext.save()
        onDone()
    }

    /// Togliere la persona non cancella il messaggio: se un giorno se ne mette un'altra, è già lì.
    private func remove() {
        Haptics.soft()
        user.trustedContactName = nil
        user.trustedContactRelation = nil
        user.trustedContactPhone = nil
        try? modelContext.save()
        onDone()
    }
}

// MARK: - Messaggio pronto

struct PresetMessageSettingView: View {
    let user: User
    let onDone: () -> Void

    @Environment(\.modelContext) private var modelContext
    @State private var message: String
    @State private var confirmBack = false
    @FocusState private var focused: Bool

    init(user: User, onDone: @escaping () -> Void) {
        self.user = user
        self.onDone = onDone
        _message = State(initialValue: user.presetMessage
                         ?? PresetMessage.suggested(to: user.trustedContactName, from: user.name))
    }

    var body: some View {
        SettingsPage(
            label: "Messaggio pronto",
            title: "Cosa le scriviamo?",
            note: "Lo vedrai prima di mandarlo, ogni volta. Così non devi trovare le parole in un brutto momento.",
            primaryEnabled: !message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
            onBack: { hasChanges ? (confirmBack = true) : onDone() },
            onPrimary: save
        ) {
            TextEditor(text: $message)
                .font(.app(21, relativeTo: .title3))
                .foregroundStyle(AppColors.ink)
                .scrollContentBackground(.hidden)
                .frame(minHeight: 120, maxHeight: 220)
                .padding(18)
                .background(AppColors.ink.opacity(0.03))
                .clipShape(RoundedRectangle(cornerRadius: AppSpacing.cardRadius))
                .focused($focused)
                .padding(.top, 28)
                .frame(maxHeight: .infinity, alignment: .top)
        }
        .confirmDiscard(
            isPresented: $confirmBack,
            title: "Esci senza salvare?",
            message: "Le modifiche al messaggio non verranno salvate.",
            discardTitle: "Esci",
            keepTitle: "Continua a modificare",
            onDiscard: onDone
        )
    }

    /// Il messaggio è diverso da quello salvato (o da quello proposto, se non ce n'era uno).
    private var hasChanges: Bool {
        let saved = user.presetMessage ?? PresetMessage.suggested(to: user.trustedContactName, from: user.name)
        return message.trimmingCharacters(in: .whitespacesAndNewlines) != saved.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func save() {
        Haptics.soft()
        user.presetMessage = message.trimmingCharacters(in: .whitespacesAndNewlines)
        try? modelContext.save()
        onDone()
    }
}

// MARK: - Cosa non è

/// «Cosa non è»: l'app non sostituisce una terapia. Lo stesso testo della prima schermata
/// dell'onboarding (`NotTherapy`), da rileggere quando si vuole.
struct NotTherapySettingView: View {
    let onDone: () -> Void

    var body: some View {
        SettingsPage(
            label: "Cosa non è",
            title: NotTherapy.settingsTitle,
            onBack: onDone
        ) {
            VStack(alignment: .leading, spacing: 18) {
                ForEach(NotTherapy.paragraphs, id: \.self) { paragraph in
                    Text(paragraph)
                        .font(.app(18, relativeTo: .body))
                        .foregroundStyle(AppColors.secondaryText(0.72))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.top, 28)
            .frame(maxHeight: .infinity, alignment: .top)
        }
    }
}

// MARK: - Dove stanno i dati

struct WhereDataView: View {
    let onDone: () -> Void

    var body: some View {
        SettingsPage(
            label: "Dove stanno",
            title: "Su questo telefono, e basta.",
            onBack: onDone
        ) {
            VStack(alignment: .leading, spacing: 18) {
                paragraph("Quello che scrivi o detti resta qui. Non va su internet e non lo legge nessuno: nemmeno chi ha fatto l'app.")
                paragraph("I testi più personali — racconti, sere, pensieri, la persona di fiducia — sono anche cifrati, con una chiave che sta solo su questo telefono.")
                paragraph("La dettatura funziona senza rete: se il telefono non sa trascrivere da solo, il microfono non compare.")
                paragraph("Puoi portarti via tutto con «Esporta tutto», o cancellarlo con «Cancella tutto».")
            }
            .padding(.top, 28)
            .frame(maxHeight: .infinity, alignment: .top)
        }
    }

    private func paragraph(_ text: String) -> some View {
        Text(text)
            .font(.app(18, relativeTo: .body))
            .foregroundStyle(AppColors.secondaryText(0.72))
            .fixedSize(horizontal: false, vertical: true)
    }
}
