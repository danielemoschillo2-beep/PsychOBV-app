import SwiftUI

/// 2d bis — «Quando te lo ricordo?» (issue #22). Subito dopo il giorno libero: gli orari dei
/// promemoria, con una riga che dice a cosa servono. Dall'issue #37 sono tre: mattina, sera e
/// «Durante il giorno», il promemoria dell'obiettivo, che si può spegnere. Toccando un orario si apre la stessa
/// pagina delle impostazioni (8b).
///
/// Su «Avanti» si chiede il permesso per le notifiche: è il momento in cui la persona ha
/// appena letto a cosa servono (prima arrivava a freddo, dopo l'onboarding). Se lo nega,
/// si va avanti lo stesso.
///
/// La sera **non promette di chiedere dell'obiettivo**: nel design la sera è un momento a sé e
/// l'obiettivo del mattino non compare mai. Schermata non presente nel design: copy di test.
struct ReminderTimesStepView: View {
    @Bindable var viewModel: OnboardingViewModel
    @Environment(\.colorScheme) private var colorScheme

    /// L'orario che si sta spostando, con la sua bozza: «←» la butta, «Va bene» la tiene.
    @State private var editing: ReminderKind?
    @State private var draft = 0
    @State private var isAsking = false

    var body: some View {
        ZStack {
            if let editing {
                ReminderTimePage(
                    kind: editing,
                    minutes: $draft,
                    onBack: close,
                    onConfirm: {
                        Haptics.soft()
                        switch editing {
                        case .morning: viewModel.morningMinutes = draft
                        case .evening: viewModel.eveningMinutes = draft
                        case .day:
                            viewModel.dayMinutes = draft
                            viewModel.dayReminderOn = true
                        }
                        close()
                    },
                    onTurnOff: turnOffAction(for: editing),
                    isOff: editing == .day && !viewModel.dayReminderOn
                )
                .transition(.opacity)
            } else {
                list
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.3), value: editing)
    }

    private var list: some View {
        ZStack {
            if let mood = viewModel.mood {
                MoodBlobBackground.forOnboardingMood(mood, dark: colorScheme == .dark)
                    .opacity(0.7)
            }

            OnboardingStepScaffold(
                step: 5,
                total: viewModel.totalSteps,
                title: "Quando te lo ricordo?",
                subtitle: "Al massimo tre notifiche al giorno. Se non le apri, non insisto.",
                content: {
                    // Con il testo grande tre righe non stanno in una schermata: allora scorrono, e
                    // in fondo sfumano (come l'avviso «Non è una terapia»), e «Avanti» resta visibile.
                    ViewThatFits(in: .vertical) {
                        rows
                        ScrollView(showsIndicators: false) {
                            rows.padding(.bottom, 32)
                        }
                        .mask {
                            LinearGradient(stops: [.init(color: .black, location: 0.85),
                                                   .init(color: .clear, location: 1)],
                                           startPoint: .top, endPoint: .bottom)
                        }
                    }
                },
                primaryTitle: "Avanti",
                primaryEnabled: !isAsking,
                primaryAction: askAndAdvance,
                background: .clear,
                onBack: viewModel.goBack
            )
        }
        .background(AppColors.backgroundAlt)
    }

    private var rows: some View {
        VStack(alignment: .leading, spacing: 0) {
            row(.morning,
                minutes: viewModel.morningMinutes,
                note: "Ti chiedo com'è partita la giornata, e scegliamo una cosa piccola.")
            Rectangle().fill(AppColors.ink.opacity(0.08)).frame(height: 1)
            row(.evening,
                minutes: viewModel.eveningMinutes,
                note: "Ti chiedo com'è andata la giornata. Due parole, e basta.")
            Rectangle().fill(AppColors.ink.opacity(0.08)).frame(height: 1)
            row(.day,
                minutes: viewModel.dayMinutes,
                isOn: viewModel.dayReminderOn,
                note: ReminderKind.day.note)

            Text("Puoi cambiarli quando vuoi, dalle impostazioni.")
                .font(.app(15, relativeTo: .footnote))
                .foregroundStyle(AppColors.smallText(0.45))
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 18)
        }
    }

    private func row(_ kind: ReminderKind, minutes: Int, isOn: Bool = true, note: String) -> some View {
        Button {
            Haptics.soft()
            draft = minutes
            editing = kind
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(kind.label)
                        .font(.app(19))
                        .foregroundStyle(AppColors.ink)
                    Spacer()
                    Text(isOn ? TimeWheel.label(minutes) : "Spento")
                        .font(.app(19))
                        .monospacedDigit()
                        .foregroundStyle(AppColors.secondaryText(0.5))
                }
                Text(note)
                    .font(.app(15, relativeTo: .subheadline))
                    .foregroundStyle(AppColors.smallText(0.5))
                    .fixedSize(horizontal: false, vertical: true)
                    .multilineTextAlignment(.leading)
            }
            .padding(.vertical, 18)
            .padding(.horizontal, 2)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint("Cambia l'orario")
    }

    /// «Non ricordarmelo»: solo per «Durante il giorno», e solo quando è acceso.
    private func turnOffAction(for kind: ReminderKind) -> (() -> Void)? {
        guard kind == .day, viewModel.dayReminderOn else { return nil }
        return {
            Haptics.soft()
            viewModel.dayReminderOn = false
            close()
        }
    }

    private func close() {
        editing = nil
    }

    private func askAndAdvance() {
        guard !isAsking else { return }
        isAsking = true
        Task {
            await NotificationManager.requestPermissionIfNeeded()
            isAsking = false
            viewModel.advance()
        }
    }
}
