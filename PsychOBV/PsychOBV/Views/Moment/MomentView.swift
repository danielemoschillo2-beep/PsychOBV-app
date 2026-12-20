import SwiftUI
import SwiftData

/// Il pensiero del momento (issue #14): cursore dell'umore, poi le parole. Si apre dalla Home.
///
/// Schermata **non presente nel design consegnato**: riusa il cursore (3b) e l'impianto delle
/// parole della sera (4a). Copy di test.
struct MomentView: View {
    /// Come si esce.
    enum Outcome {
        /// «Chiudi»: niente salvato.
        case closed
        /// Salvato: nella Home il colore nuovo spunta piano.
        case saved
        /// Salvato, poi la pagina di supporto (Fase 10): nella Home il colore c'è già, senza
        /// animazione. Dopo una pagina così niente effetti (deciso il 30 settembre 2026).
        case savedAfterSupport
    }

    let user: User
    let onClose: (_ outcome: Outcome) -> Void

    @Environment(\.modelContext) private var modelContext
    @Environment(\.colorScheme) private var colorScheme
    @State private var viewModel = MomentViewModel()
    @State private var confirmClose = false

    var body: some View {
        ZStack {
            AppColors.backgroundAlt.ignoresSafeArea()

            switch viewModel.step {
            case .color:
                MoodSliderView(
                    header: .time,
                    title: "Come va adesso?",
                    value: $viewModel.moodValue,
                    hasMoved: $viewModel.hasMovedMood,
                    // Niente «Lascia stare»: per uscire c'è «Chiudi» in alto, uguale nei due passaggi.
                    secondaryTitle: nil,
                    onContinue: { withAnimation(.washIn) { viewModel.continueToWords() } }
                )
                .transition(.opacity)

            case .words:
                CheckInBackground(mood: viewModel.mood, dark: colorScheme == .dark,
                                  screen: .evening, variant: "pensiero")
                    .transition(.washIn)
                MomentWordsView(viewModel: viewModel) {
                    withAnimation(.easeInOut(duration: 0.45)) { viewModel.save() }
                    if viewModel.step != .support { onClose(.saved) }
                }
                .transition(.opacity)

            case .support:
                // Il pensiero è già salvato: «Torna alla Home» chiude e basta.
                TalkView(user: user, start: .support, noGoalToday: false) { onClose(.savedAfterSupport) }
                    .transition(.opacity)
            }
        }
        // Una via d'uscita sempre visibile, se il tasto in Home è stato toccato per sbaglio:
        // chiude senza salvare niente, da qualunque dei due passaggi. Nel supporto no: lì il
        // pensiero è già salvato, e la pagina ha il suo «Torna alla Home».
        .overlay(alignment: .topTrailing) {
            if viewModel.step != .support {
                closeButton
            }
        }
        .confirmDiscard(
            isPresented: $confirmClose,
            title: "Chiudi senza salvare?",
            message: "Il pensiero e le parole che hai scritto non verranno salvati.",
            discardTitle: "Chiudi"
        ) { onClose(.closed) }
        .onAppear { viewModel.start(context: modelContext, user: user) }
        // Il supporto è una pagina di Parliamone: finché è aperta, l'app non cambia schermata da
        // sola (né la sera, né il giorno nuovo), come al mattino.
        .onChange(of: viewModel.step) { _, step in
            TalkSession.isOpen = step == .support
        }
        .onDisappear { TalkSession.isOpen = false }
    }

    private var closeButton: some View {
        Button("Chiudi") {
            Haptics.soft()
            // Con delle parole già scritte si chiede prima (issue #20).
            if viewModel.step == .words && viewModel.text.hasWrittenText {
                confirmClose = true
            } else {
                onClose(.closed)
            }
        }
        .font(.app(15))
        .foregroundStyle(AppColors.smallText(0.6))
        .padding(.top, 10)
        .padding(.trailing, AppSpacing.screenHorizontal)
        .accessibilityHint("Chiude senza salvare")
    }
}

/// Le parole del pensiero. Facoltative: «Salva» tiene anche solo il colore.
struct MomentWordsView: View {
    @Bindable var viewModel: MomentViewModel
    let onSave: () -> Void

    @FocusState private var isWriting: Bool
    @State private var dictation = DictationController()

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            EveningTimeLabel()
                .padding(.top, 16)

            Text("Vuoi dire qualcosa?")
                .font(.app(37, weight: .medium, relativeTo: .title))
                .tracking(-1.4)
                .foregroundStyle(AppColors.ink)
                .fixedSize(horizontal: false, vertical: true)

            VStack(alignment: .leading, spacing: 10) {
                TextEditor(text: $viewModel.text)
                    .font(.app(22, relativeTo: .title3))
                    .foregroundStyle(AppColors.secondaryText(0.78))
                    .scrollContentBackground(.hidden)
                    .focused($isWriting)
                    .frame(maxHeight: .infinity)
                    .overlay(alignment: .topLeading) {
                        if viewModel.text.isEmpty {
                            Text(dictation.state == .listening ? "Ti ascolto…" : "Se vuoi, scrivi qui")
                                .font(.app(22, relativeTo: .title3))
                                .foregroundStyle(AppColors.softText(0.32))
                                .padding(.top, 8)
                                .padding(.leading, 5)
                                .allowsHitTesting(false)
                        }
                    }
                    .overlay(alignment: .bottomTrailing) {
                        if dictation.isAvailable {
                            DictationButton(
                                dictation: dictation,
                                text: $viewModel.text,
                                onStart: { isWriting = false },
                                onDictated: { viewModel.usedDictation = true }
                            )
                        }
                    }

                DictationHint(state: dictation.state)
            }

            PrimaryButton(title: "Salva") {
                dictation.stop()
                isWriting = false
                Haptics.soft()
                onSave()
            }
        }
        .padding(.horizontal, AppSpacing.screenHorizontal)
        .padding(.bottom, 44)
        .onDisappear { dictation.stop() }
    }
}
