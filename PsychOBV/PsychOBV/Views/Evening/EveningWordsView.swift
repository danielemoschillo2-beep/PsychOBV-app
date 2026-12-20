import SwiftUI

/// 4a — le parole. Lo sfondo è già del colore scelto in 4b: si scrive dentro l'umore.
/// «Stasera lascio stare» è la via d'uscita: il colore resta salvato, le parole no, e la
/// serie non ne risente.
struct EveningWordsView: View {
    @Bindable var viewModel: EveningCheckInViewModel

    @FocusState private var isWriting: Bool
    @State private var dictation = DictationController()
    @State private var confirmLeave = false

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            EveningTimeLabel()
                .padding(.top, 16)

            EveningQuestion()

            VStack(alignment: .leading, spacing: 10) {
                TextEditor(text: $viewModel.text)
                    .font(.app(22, relativeTo: .title3))
                    .foregroundStyle(AppColors.secondaryText(0.78))
                    .scrollContentBackground(.hidden)
                    .focused($isWriting)
                    .frame(maxHeight: .infinity)
                    .overlay(alignment: .topLeading) {
                        if viewModel.text.isEmpty {
                            Text(dictation.state == .listening ? "Ti ascolto…" : "Scrivi qui")
                                .font(.app(22, relativeTo: .title3))
                                .foregroundStyle(AppColors.softText(0.32))
                                .padding(.top, 8)
                                .padding(.leading, 5)
                                .allowsHitTesting(false)
                        }
                    }
                    // Come al mattino: solo sul telefono, e se non si può il microfono non c'è.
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

            VStack(spacing: 11) {
                PrimaryButton(title: "Ho finito", isOn: viewModel.canFinish) {
                    dictation.stop()
                    isWriting = false
                    Haptics.soft()
                    viewModel.finish()
                }
                .disabled(!viewModel.canFinish)

                SecondaryTextButton(title: "Stasera lascio stare") {
                    dictation.stop()
                    isWriting = false
                    // Con delle parole già scritte si chiede prima: il tasto sta subito sotto
                    // «Ho finito» ed è facile toccarlo per sbaglio (issue #20).
                    if viewModel.text.hasWrittenText {
                        confirmLeave = true
                    } else {
                        viewModel.leaveWords()
                    }
                }
            }
        }
        .padding(.horizontal, AppSpacing.screenHorizontal)
        .padding(.bottom, 44)
        .onDisappear { dictation.stop() }
        // La tastiera non si apre da sola (issue #20): il design mostra il cursore già nel campo,
        // ma così «Stasera lascio stare» saliva sotto il dito appena arrivati.
        .confirmDiscard(
            isPresented: $confirmLeave,
            title: "Lasci stare?",
            message: "Le parole che hai scritto non verranno salvate. Il colore di stasera resta.",
            discardTitle: "Lascia stare",
            onDiscard: viewModel.leaveWords
        )
    }
}
