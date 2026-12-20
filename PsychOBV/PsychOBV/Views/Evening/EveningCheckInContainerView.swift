import SwiftUI
import SwiftData

/// La riflessione della sera: 4b (il colore) → 4a (le parole) → 4c (la chiusura). Con parole di
/// rischio o di violenza, al posto della chiusura la pagina di supporto (Fase 10).
///
/// Lo sfondo sta qui e non nelle singole schermate: si riempie in 4b e **resta lo stesso**
/// in 4a e 4c («si scrive dentro l'umore»). Composizione generata come nel resto dell'app,
/// con una variante sua così non è identica a quella del mattino.
struct EveningCheckInContainerView: View {
    let user: User
    /// La sera dell'onboarding fatto tardi: il colore è già quello dell'onboarding (issue #21).
    var startsFromOnboardingMood = false
    let onFinished: () -> Void

    @Environment(\.modelContext) private var modelContext
    @Environment(\.colorScheme) private var colorScheme
    @State private var viewModel = EveningCheckInViewModel()

    var body: some View {
        ZStack {
            AppColors.background.ignoresSafeArea()

            // Mentre si sceglie, il colore lo porta il cursore stesso (tutto lo schermo che
            // cambia). Dalle parole in poi resta la composizione di quell'umore; nel supporto i
            // colori dell'umore spariscono, come in Parliamone.
            if viewModel.step != .color, viewModel.step != .support, let mood = viewModel.mood {
                CheckInBackground(mood: mood, dark: colorScheme == .dark, screen: .evening, variant: "sera")
                    .id(mood)
                    .transition(.washIn)
            }

            Group {
                switch viewModel.step {
                case .color:
                    MoodSliderView(
                        header: .time,
                        title: "Com'è andata oggi?",
                        subtitle: "Scorri a sinistra o a destra, in qualunque punto.",
                        value: $viewModel.moodValue,
                        hasMoved: $viewModel.hasMovedMood,
                        primaryTitle: "Avanti",
                        secondaryTitle: "Stasera lascio stare",
                        onContinue: viewModel.continueToWords,
                        onSkip: {
                            viewModel.skipTonight()
                            onFinished()
                        }
                    )
                case .words:
                    EveningWordsView(viewModel: viewModel)
                case .closing:
                    EveningClosingView(name: viewModel.userName, onClose: onFinished)
                case .support:
                    // Le parole sono già salvate: «Torna alla Home» chiude e basta.
                    TalkView(user: user, start: .support, noGoalToday: false, onClose: onFinished)
                }
            }
            .transition(.opacity)
        }
        .animation(.easeInOut(duration: 0.45), value: viewModel.step)
        .onAppear {
            viewModel.start(context: modelContext, user: user)
            if startsFromOnboardingMood { viewModel.startFromOnboardingMood(of: user) }
        }
        // Il supporto è una pagina di Parliamone: finché è aperta, l'app non cambia schermata da
        // sola (il giorno nuovo alle 4), come al mattino.
        .onChange(of: viewModel.step) { _, step in
            TalkSession.isOpen = step == .support
        }
        .onDisappear { TalkSession.isOpen = false }
    }
}

/// «SONO LE 21:30» — l'ora vera (percepita dall'app), non quella del promemoria.
struct EveningTimeLabel: View {
    var body: some View {
        Text("Sono le \(AppClock.shared.now.formatted(.dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits)))")
            .textCase(.uppercase)
            .font(.app(11.5, weight: .medium))
            .tracking(1.05)
            .foregroundStyle(AppColors.smallText(0.42))
    }
}

/// «Com'è andata oggi?» — la sola domanda della sera.
struct EveningQuestion: View {
    var body: some View {
        Text("Com'è andata oggi?")
            .font(.app(39, weight: .medium, relativeTo: .title))
            .tracking(-1.5)
            .foregroundStyle(AppColors.ink)
            .fixedSize(horizontal: false, vertical: true)
    }
}
