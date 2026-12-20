import SwiftUI
import SwiftData

/// Orchestratore del check-in del mattino: 3a → 3b → la risposta del motore (3c, 3d, 10c, 10d,
/// «Oggi c'è già», pausa proposta, fatto grave, supporto).
/// Chiama `onFinished` quando la giornata ha una risposta salvata, qualunque essa sia —
/// anche «nessun obiettivo», che è una risposta a tutti gli effetti. Il supporto si salva appena
/// compare, e `onFinished` arriva quando la persona torna alla Home. Arriva anche dalla riga di
/// «Cosa è successo?», prima del racconto (Fase 10).
struct MorningCheckInContainerView: View {
    let user: User
    let onFinished: () -> Void

    @Environment(\.modelContext) private var modelContext
    @State private var viewModel = MorningCheckInViewModel()
    /// La spiegazione della prima volta: una volta sola, per sempre.
    @AppStorage("intro.morningSeen") private var introSeen = false
    /// I giorni saltati di cui chiedere conto, prima di tutto il resto.
    @State private var pending: DayRollover.Pending?

    var body: some View {
        Group {
            if !introSeen {
                FirstTimeIntroView {
                    withAnimation(.easeInOut(duration: 0.5)) { introSeen = true }
                }
                .transition(.opacity)
            } else if let pending {
                MissedDayView(pending: pending) { answer, note, usesShield, dictated in
                    // L'albero di prima va preso adesso: la decisione può azzerare la serie.
                    let before = TreeStory.tree(user: user, context: modelContext)
                    let broken = DayRollover.resolve(
                        pending, answer: answer, note: note, usesShield: usesShield,
                        noteIsDictated: dictated, user: user, context: modelContext
                    )
                    // La rete di sicurezza (Fase 10): con parole di rischio nella riga, al posto
                    // del racconto arriva la pagina di supporto, e oggi è un giorno di supporto.
                    viewModel.supportIfNeeded(afterMissedDay: note)
                    // Lo slancio perso (passo 3): le foglie cadono se c'erano, ma mai prima del
                    // supporto.
                    if broken, !before.leaves.isEmpty, viewModel.step != .support {
                        return LostMomentum(tree: before,
                                            record: DayRollover.longestStreak(user: user, context: modelContext))
                    }
                    closeMissedDay()
                    return nil
                } onSceneEnd: {
                    closeMissedDay()
                }
                .transition(.opacity)
            } else {
                steps
            }
        }
        .animation(.easeInOut(duration: 0.45), value: viewModel.step)
        .onAppear {
            viewModel.start(context: modelContext, user: user)
            pending = DayRollover.pending(user: user, context: modelContext)
        }
        // Il supporto è una pagina di Parliamone: finché è aperta, l'app non cambia schermata da
        // sola (né la sera, né il giorno nuovo), come quando la si apre dalla Home.
        .onChange(of: viewModel.step) { _, step in
            TalkSession.isOpen = step == .support
        }
        .onDisappear { TalkSession.isOpen = false }
    }

    private func closeMissedDay() {
        withAnimation(.easeInOut(duration: 0.5)) { pending = nil }
    }

    @ViewBuilder
    private var steps: some View {
        Group {
            switch viewModel.step {
            case .story:
                MorningStoryView(viewModel: viewModel, onSubmit: viewModel.finishStory)

            case .mood:
                MoodSliderView(
                    value: $viewModel.moodValue,
                    hasMoved: $viewModel.hasMovedMood,
                    onContinue: { Task { await viewModel.submitStory(withMood: true) } },
                    onSkip: { Task { await viewModel.submitStory(withMood: false) } }
                )

            case .thinking, .appGoal:
                GoalByAppView(
                    viewModel: viewModel,
                    isThinking: viewModel.step == .thinking,
                    onKeep: {
                        viewModel.keepProposedGoal()
                        onFinished()
                    },
                    onAnother: viewModel.proposeAnother
                )

            case .userGoal:
                GoalByUserView(
                    viewModel: viewModel,
                    onKeep: {
                        viewModel.keepTypedGoal()
                        onFinished()
                    },
                    onPickSuggested: { suggestion in
                        viewModel.keepSuggested(suggestion)
                        onFinished()
                    }
                )

            case .fullDay:
                FullDayView(
                    mood: viewModel.chosenMood,
                    valence: viewModel.chosenValence,
                    onAccept: {
                        viewModel.acceptFullDay()
                        onFinished()
                    },
                    onRequestAnyway: viewModel.requestGoalAnyway
                )

            case .firstDayPause:
                FirstDayPauseView(
                    weekdayName: viewModel.pauseDayName,
                    mood: viewModel.chosenMood,
                    valence: viewModel.chosenValence,
                    onStart: viewModel.startDespitePause,
                    onKeepFree: viewModel.keepPauseDay
                )

            case .pauseDay:
                PauseDayView(
                    weekdayName: viewModel.pauseDayName,
                    mood: viewModel.chosenMood,
                    valence: viewModel.chosenValence,
                    onAccept: {
                        viewModel.acceptPauseDay()
                        onFinished()
                    },
                    // Dove porti «Ti dico come sto» non è ancora deciso (non è la sera: è mattina).
                    // Per ora chiude come «Ci vediamo domani».
                    onTellHow: {
                        viewModel.acceptPauseDay()
                        onFinished()
                    }
                )

            case .commitment:
                CommitmentView(
                    name: viewModel.commitmentName,
                    mood: viewModel.chosenMood,
                    valence: viewModel.chosenValence,
                    progressFrom: viewModel.progressFrom,
                    onAccept: {
                        viewModel.acceptCommitment()
                        onFinished()
                    },
                    onAnother: viewModel.declineCommitment
                )

            case .pauseProposal:
                PauseProposalView(
                    mood: viewModel.chosenMood,
                    valence: viewModel.chosenValence,
                    onAccept: {
                        viewModel.acceptPauseDay()
                        onFinished()
                    },
                    onDecline: viewModel.declinePauseProposal
                )

            case .grave:
                GraveNewsView(
                    onNothing: {
                        viewModel.acceptPauseDay()
                        onFinished()
                    },
                    onSmallThing: viewModel.chooseSmallThing
                )

            case .support:
                // Il giorno è già salvato: «Torna alla Home» chiude e basta.
                TalkView(user: user, start: .support, onClose: onFinished)
            }
        }
    }
}
