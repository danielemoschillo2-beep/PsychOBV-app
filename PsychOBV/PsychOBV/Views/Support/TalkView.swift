import SwiftUI

/// «Parliamone» dopo la conferma (7d): la pagina (7a), il respiro (7b), il messaggio (7c).
/// Fase 11, settembre 2026. Da qui passa anche il messaggio di supporto (Fasi 9 e 10): la stessa
/// pagina, con due righe sopra, dopo il racconto del mattino, le parole della sera, un pensiero
/// del momento o la riga del giorno saltato.
///
/// **Cambio di registro** (design, sezione 7): qui spariscono i colori dell'umore, l'obiettivo,
/// la serie e le animazioni d'ingresso, e anche l'unica macchia del design (issue #30).
/// L'unica animazione è il cerchio del respiro. La serietà sta nell'assenza.
struct TalkView: View {
    enum Step { case page, support, breathe, message }

    let user: User
    var start: Step = .page
    /// Nel supporto: oggi l'obiettivo non c'è («Oggi niente obiettivi.»). Vero la mattina e dopo
    /// il giorno saltato; la sera e dopo un pensiero del momento no, perché la giornata ha già il
    /// suo obiettivo, o è finita.
    var noGoalToday = true
    let onClose: () -> Void

    @State private var step: Step?

    var body: some View {
        // Fra un passo e l'altro niente animazione: si cambia schermata e basta.
        switch step ?? start {
        case .page:
            TalkPage(contactName: contactName, onBreathe: { step = .breathe },
                     onMessage: { step = .message }, onClose: onClose)
        case .support:
            SupportPage(contactName: contactName, noGoalToday: noGoalToday, onBreathe: { step = .breathe },
                        onMessage: { step = .message }, onClose: onClose)
        case .breathe:
            BreatheView(onDone: { step = home })
        case .message:
            TalkMessageView(contactName: contactName, phone: user.trustedContactPhone,
                            message: message, onDone: { step = home })
        }
    }

    /// Dal respiro e dal messaggio si torna alla pagina da cui si è partiti.
    private var home: Step { start == .support ? .support : .page }

    private var contactName: String? {
        user.trustedContactName.flatMap { $0.trimmingCharacters(in: .whitespaces).isEmpty ? nil : $0 }
    }

    /// Quello scritto nell'onboarding o nelle impostazioni; se non c'è, quello che l'app propone.
    private var message: String {
        if let preset = user.presetMessage, !preset.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return preset
        }
        return PresetMessage.suggested(to: contactName, from: user.name)
    }
}

// MARK: - Aperto

/// «Parliamone» è aperto (7d, o 7a–7c). Finché lo è, l'app non cambia schermata da sola: né la
/// sera che partiva al rientro, né il giorno nuovo a mezzanotte (trovato con l'issue #30, 24
/// settembre 2026). Chi esce per chiamare il 112 o per scrivere, e poi torna, deve ritrovare
/// Parliamone, non «Com'è andata oggi?».
///
/// Non è osservato apposta: chiusa Parliamone, la sera non salta fuori subito, aspetta la
/// prossima apertura dell'app. Il giorno nuovo invece, se nel frattempo è cambiato, arriva
/// appena si chiude (`talkSessionEnded`).
@MainActor
enum TalkSession {
    static var isOpen = false {
        didSet {
            if oldValue && !isOpen {
                NotificationCenter.default.post(name: .talkSessionEnded, object: nil)
            }
        }
    }
}

extension Notification.Name {
    static let talkSessionEnded = Notification.Name("talkSessionEnded")
}

// MARK: - 7a, la pagina

private struct TalkPage: View {
    let contactName: String?
    let onBreathe: () -> Void
    let onMessage: () -> Void
    let onClose: () -> Void

    var body: some View {
        ZStack {
            TalkBackdrop()

            VStack(alignment: .leading, spacing: 0) {
                TalkHeader(label: "Parliamone", accessibility: "Torna alla Home", onBack: onClose)

                Text("Tre cose che puoi fare adesso.")
                    .font(.app(32, weight: .medium, relativeTo: .title))
                    .tracking(-1.1)
                    .foregroundStyle(AppColors.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 22)

                TalkActions(contactName: contactName, onBreathe: onBreathe, onMessage: onMessage)
                    .padding(.top, 36)

                Spacer(minLength: 24)
            }
            .padding(.top, TalkHeader.top)
            .padding(.horizontal, AppSpacing.screenHorizontal)
            .padding(.bottom, 40)
        }
        .swipeBack(onClose)
    }
}

/// Le tre cose di Parliamone: allo stesso livello, tutte al primo tocco. Il 112 sta nel gruppo,
/// non in una nota in fondo (design). In 7a e nel messaggio di supporto.
private struct TalkActions: View {
    let contactName: String?
    let onBreathe: () -> Void
    let onMessage: () -> Void

    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(spacing: 13) {
            TalkCard(title: "Respira con me",
                     detail: "Tre minuti, guidati. Puoi fermarti quando vuoi.",
                     style: .quiet, action: onBreathe)
            TalkCard(title: contactName.map { "Scrivi a \($0)" } ?? "Scrivi a qualcuno",
                     detail: contactName == nil
                        ? "Il messaggio è già pronto. Scegli tu a chi mandarlo."
                        : "La persona che hai scelto tu. Il messaggio è già pronto.",
                     style: .filled, action: onMessage)
            // iOS chiede sempre conferma prima di chiamare: un tocco per sbaglio non
            // fa partire niente.
            TalkCard(title: "Chiama il 112",
                     detail: "Se è un'emergenza. Anche se non sei sicuro che lo sia.",
                     style: .outlined) {
                if let url = URL(string: "tel://112") { openURL(url) }
            }
        }
    }
}

// MARK: - Il supporto

/// Il messaggio di supporto (Fase 9, passo 7): nel racconto del mattino ci sono parole di rischio
/// o di violenza. Niente obiettivo; due righe, e sotto le tre cose di Parliamone, subito (deciso
/// da Daniele, 29 settembre 2026). Dal 30 settembre anche dopo le parole della sera, un pensiero
/// del momento e la riga del giorno saltato (Fase 10), con la seconda riga senza «Oggi niente
/// obiettivi» quando l'obiettivo c'è già stato. Copy **provvisorio**: le parole, la lista e il
/// numero da mostrare si fanno con la psicologa, prima che l'app la usi qualcun altro.
private struct SupportPage: View {
    let contactName: String?
    let noGoalToday: Bool
    let onBreathe: () -> Void
    let onMessage: () -> Void
    let onClose: () -> Void

    var body: some View {
        ZStack {
            TalkBackdrop()

            // Col testo grande le tre carte possono non starci: solo allora si scorre.
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Grazie di averlo scritto.")
                        .font(.app(32, weight: .medium, relativeTo: .title))
                        .tracking(-1.1)
                        .foregroundStyle(AppColors.ink)
                        .fixedSize(horizontal: false, vertical: true)

                    Text(noGoalToday ? "Oggi niente obiettivi. Se ti va, una di queste cose, adesso."
                                     : "Se ti va, una di queste cose, adesso.")
                        .font(.app(18, relativeTo: .body))
                        .foregroundStyle(AppColors.secondaryText(0.55))
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 14)

                    TalkActions(contactName: contactName, onBreathe: onBreathe, onMessage: onMessage)
                        .padding(.top, 32)

                    SecondaryTextButton(title: "Torna alla Home", action: onClose)
                        .padding(.top, 14)
                }
                .padding(.top, 74)
                .padding(.horizontal, AppSpacing.screenHorizontal)
                .padding(.bottom, 40)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }
}

private struct TalkCard: View {
    enum Style { case quiet, filled, outlined }

    let title: String
    let detail: String
    let style: Style
    let action: () -> Void

    var body: some View {
        Button {
            Haptics.soft()
            action()
        } label: {
            VStack(alignment: .leading, spacing: 7) {
                Text(title)
                    .font(.app(23, weight: .medium, relativeTo: .title3))
                    .foregroundStyle(style == .filled ? AppColors.primaryButtonText : AppColors.ink)
                Text(detail)
                    .font(.app(16))
                    .foregroundStyle(style == .filled
                                     ? AppColors.primaryButtonText.opacity(0.68)
                                     : AppColors.smallText(0.6))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 23)
            .padding(.horizontal, 24)
            .padding(.bottom, 25)
            .background {
                let shape = RoundedRectangle(cornerRadius: AppSpacing.cardRadius)
                switch style {
                case .quiet: shape.fill(AppColors.quietCard)
                case .filled: shape.fill(AppColors.primaryButtonBackground)
                case .outlined: shape.strokeBorder(AppColors.ink.opacity(0.3), lineWidth: 1)
                }
            }
            .contentShape(RoundedRectangle(cornerRadius: AppSpacing.cardRadius))
        }
        .buttonStyle(TalkPressStyle())
    }
}

/// Premuto si alza di due punti, come i pulsanti del design (`translateY(-2px)`).
private struct TalkPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .offset(y: configuration.isPressed ? -2 : 0)
            .animation(.timingCurve(0.16, 0.84, 0.28, 1, duration: 0.45), value: configuration.isPressed)
    }
}

// MARK: - 7b, il respiro

/// Un disco che si allarga dentro un anello fisso, così si vede dove arrivare. 11 secondi a
/// giro: 4 inspira, 2 trattieni, 5 espira. Al centro la parola e i secondi che scendono.
/// La carta promette tre minuti: dopo 16 giri (2 minuti e 56) si ferma da solo.
private struct BreatheView: View {
    let onDone: () -> Void

    @State private var started = Date.now
    @State private var finished = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme

    static let cycle: Double = 11
    static let rounds = 16

    var body: some View {
        ZStack {
            TalkBackdrop()

            VStack(spacing: 0) {
                TalkHeader(label: "Respira con me", accessibility: "Basta così", onBack: onDone)
                    .frame(maxWidth: .infinity, alignment: .leading)

                Spacer(minLength: 20)

                TimelineView(.animation(paused: finished)) { timeline in
                    BreathFrame(
                        elapsed: finished ? nil : timeline.date.timeIntervalSince(started),
                        reduceMotion: reduceMotion,
                        dark: colorScheme == .dark,
                        onFinish: { finished = true }
                    )
                }

                Spacer(minLength: 20)

                VStack(spacing: 4) {
                    if finished {
                        Button {
                            Haptics.soft()
                            started = .now
                            finished = false
                        } label: {
                            Text("Ricomincia")
                                .font(.app(16))
                                .foregroundStyle(AppColors.secondaryText(0.75))
                                .padding(.vertical, 12)
                                .padding(.horizontal, 22)
                        }
                        .buttonStyle(.plain)
                    }
                    Button(action: onDone) {
                        Text("Basta così")
                            .font(.app(15))
                            .foregroundStyle(AppColors.smallText(0.55))
                            .padding(.vertical, 12)
                            .padding(.horizontal, 22)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.top, TalkHeader.top)
            .padding(.horizontal, AppSpacing.screenHorizontal)
            .padding(.bottom, 28)
        }
        .swipeBack(onDone)
        // Tre minuti senza toccare lo schermo: senza questo il telefono si spegne a metà.
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
    }
}

/// Un fotogramma del respiro, dato il tempo trascorso (`nil` = finito, disco a riposo).
private struct BreathFrame: View {
    let elapsed: Double?
    let reduceMotion: Bool
    let dark: Bool
    let onFinish: () -> Void

    private enum Phase: Int { case inhale, hold, exhale }

    var body: some View {
        let state = self.state
        VStack(spacing: 52) {
            ZStack {
                Circle()
                    .strokeBorder(AppColors.ink.opacity(dark ? 0.28 : 0.14), lineWidth: 1)
                Circle()
                    .fill(dark ? Color(hex: AppColors.Dark.raisedCard) : AppColors.ink.opacity(0.045))
                    .shadow(color: dark ? .black.opacity(0.45) : AppColors.ink.opacity(0.07), radius: 20, y: 4)
                    .scaleEffect(reduceMotion ? 1 : state.scale)
                    .opacity(reduceMotion ? 0.75 : state.opacity)
                VStack(spacing: 9) {
                    Text(state.word)
                        .font(.app(27, relativeTo: .title2))
                        .foregroundStyle(AppColors.ink)
                    Text(state.seconds)
                        .font(.app(15))
                        .monospacedDigit()
                        .foregroundStyle(AppColors.smallText(0.45))
                }
            }
            .frame(width: 250, height: 250)
            .accessibilityElement(children: .combine)

            Text(elapsed == nil ? "Puoi fermarti qui, o ricominciare." : "Segui il cerchio. Non serve farlo bene.")
                .font(.app(17))
                .multilineTextAlignment(.center)
                .foregroundStyle(AppColors.smallText(0.55))
                .fixedSize(horizontal: false, vertical: true)
        }
        // Un tocco leggerissimo a ogni cambio di fase, per seguire anche a occhi chiusi
        // (deciso con Daniele, settembre 2026: il design non lo prevedeva).
        .onChange(of: state.phaseKey) { _, key in
            if key >= 0 { Haptics.breath() }
        }
        .onChange(of: state.isOver) { _, over in
            if over { onFinish() }
        }
        .onAppear { if elapsed != nil { Haptics.breath() } }
    }

    private var state: (scale: CGFloat, opacity: Double, word: String, seconds: String, phaseKey: Int, isOver: Bool) {
        guard let elapsed else { return (0.62, 0.55, "Tre minuti.", " ", -1, true) }
        let total = BreatheView.cycle * Double(BreatheView.rounds)
        guard elapsed < total else { return (0.62, 0.55, "Tre minuti.", " ", -1, true) }

        let round = Int(elapsed / BreatheView.cycle)
        let t = elapsed - Double(round) * BreatheView.cycle
        let phase: Phase, end: Double, grow: Double
        switch t {
        case ..<4:
            phase = .inhale; end = 4; grow = ease(t / 4)
        case ..<6:
            phase = .hold; end = 6; grow = 1
        default:
            phase = .exhale; end = 11; grow = 1 - ease((t - 6) / 5)
        }
        // I keyframe del design: da .62 a 1, opacità da .55 a .95.
        let left = max(Int((end - t).rounded(.up)), 1)
        let word = switch phase {
        case .inhale: "Inspira"
        case .hold: "Trattieni"
        case .exhale: "Espira"
        }
        return (0.62 + 0.38 * grow, 0.55 + 0.4 * grow, word,
                left == 1 ? "1 secondo" : "\(left) secondi",
                round * 3 + phase.rawValue, false)
    }

    /// `ease-in-out` del CSS, abbastanza vicino: parte e arriva piano.
    private func ease(_ p: Double) -> Double { 0.5 - cos(.pi * min(max(p, 0), 1)) / 2 }
}

// MARK: - 7c, il messaggio

private struct TalkMessageView: View {
    let contactName: String?
    let phone: String?
    let onDone: () -> Void

    @State private var text: String
    @State private var composing = false
    @State private var confirmLeave = false
    @FocusState private var editing: Bool
    private let original: String

    init(contactName: String?, phone: String?, message: String, onDone: @escaping () -> Void) {
        self.contactName = contactName
        self.phone = phone
        self.onDone = onDone
        original = message
        _text = State(initialValue: message)
    }

    var body: some View {
        ZStack {
            TalkBackdrop()
                .onTapGesture { editing = false }

            VStack(alignment: .leading, spacing: 0) {
                TalkHeader(label: contactName.map { "A \($0)" } ?? "Il messaggio",
                           accessibility: "Non ora", onBack: leave)

                Spacer(minLength: 16)

                VStack(alignment: .leading, spacing: 22) {
                    Text("Il messaggio è già scritto.")
                        .font(.app(30, weight: .medium, relativeTo: .title))
                        .tracking(-1)
                        .foregroundStyle(AppColors.ink)
                        .fixedSize(horizontal: false, vertical: true)

                    // Si può cambiare qui, solo per questa volta: quello salvato resta com'è.
                    TextEditor(text: $text)
                        .font(.app(20, relativeTo: .title3))
                        .foregroundStyle(AppColors.ink)
                        .scrollContentBackground(.hidden)
                        .focused($editing)
                        .frame(minHeight: 90, maxHeight: 180)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 17)
                        .padding(.vertical, 14)
                        .background(AppColors.quietCard, in: RoundedRectangle(cornerRadius: AppSpacing.cardRadius))

                    // Col nome e non «a lei»: la persona di fiducia può essere chiunque.
                    Text("Puoi cambiarlo o mandarlo così. \(contactName.map { "A \($0)" } ?? "A chi lo mandi") non arriva niente dell'app: né i tuoi obiettivi, né come hai segnato le giornate.")
                        .font(.app(16))
                        .foregroundStyle(AppColors.smallText(0.55))
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 16)

                VStack(spacing: 11) {
                    Button {
                        Haptics.soft()
                        editing = false
                        composing = true
                    } label: {
                        Text("Manda")
                            .font(.app(18, weight: .medium))
                            .foregroundStyle(AppColors.primaryButtonText)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 20)
                            .background(AppColors.primaryButtonBackground,
                                        in: RoundedRectangle(cornerRadius: AppSpacing.cardRadius))
                    }
                    .buttonStyle(TalkPressStyle())
                    .disabled(trimmed.isEmpty)

                    Button(action: leave) {
                        Text("Non ora")
                            .font(.app(16))
                            .foregroundStyle(AppColors.smallText(0.55))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 18)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.top, TalkHeader.top)
            .padding(.horizontal, AppSpacing.screenHorizontal)
            .padding(.bottom, 40)
        }
        .swipeBack(leave)
        .messageComposer(isPresented: $composing, recipient: phone, body: trimmed) { sent in
            if sent { onDone() }
        }
        .confirmDiscard(
            isPresented: $confirmLeave,
            title: "Lasci stare il messaggio?",
            message: "Le modifiche di adesso non restano. Il messaggio pronto resta com'era.",
            discardTitle: "Lascia stare",
            onDiscard: onDone
        )
    }

    private var trimmed: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// Se il testo è stato cambiato si chiede prima di buttarlo via (issue #20).
    private func leave() {
        if trimmed != original.trimmingCharacters(in: .whitespacesAndNewlines) {
            confirmLeave = true
        } else {
            onDone()
        }
    }
}

// MARK: - Testata

/// «← PARLIAMONE» in alto a sinistra, subito sotto l'ora, come nelle impostazioni. Il design la
/// metteva a 74 punti dal bordo contando la barra dell'ora: nell'app finiva quasi a metà
/// schermo. C'è in tutte e tre le schermate (deciso con Daniele, 24 settembre 2026): in 7b e
/// 7c fa quello che fanno «Basta così» e «Non ora», che restano in fondo.
private struct TalkHeader: View {
    static let top: CGFloat = 16

    let label: String
    let accessibility: String
    let onBack: () -> Void

    var body: some View {
        Button(action: onBack) {
            HStack(spacing: 13) {
                Text("←")
                    .font(.app(26, weight: .light))
                Text(label.uppercased())
                    .font(.app(11.5, weight: .medium))
                    .tracking(1.05)
            }
            .foregroundStyle(AppColors.smallText(0.5))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibility)
    }
}

// MARK: - Sfondo

/// Il fondo di Parliamone: solo il fondo, niente macchie. Il design ne aveva una corallo tenue,
/// ma sembrava il colore di «piena» (issue #30): qui dentro nessun colore deve ricordare una
/// giornata. Scelto da Daniele il 24 settembre 2026, fra corallo, luce neutra e niente.
struct TalkBackdrop: View {
    var body: some View {
        AppColors.plainBackground.ignoresSafeArea()
    }
}
