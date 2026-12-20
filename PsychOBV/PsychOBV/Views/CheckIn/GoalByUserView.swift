import SwiftUI

/// 3d — il racconto è troppo vago (o è il primissimo giorno, o due «Dammene un altro» non sono
/// bastati): l'obiettivo lo scrive la persona.
struct GoalByUserView: View {
    @Bindable var viewModel: MorningCheckInViewModel
    let onKeep: () -> Void
    let onPickSuggested: (String) -> Void

    @Environment(\.colorScheme) private var colorScheme
    @FocusState private var isWriting: Bool

    /// Gli esempi servono a chi non sa da dove cominciare: appena si scrive il proprio obiettivo
    /// si dissolvono, e ricompaiono se il campo torna vuoto. Così non si tocca un esempio per
    /// sbaglio buttando via quello che si è scritto (issue #20, scelto al posto di una conferma).
    private var showsSuggestions: Bool {
        !viewModel.suggestedGoals.isEmpty && !viewModel.typedGoal.hasWrittenText
    }

    var body: some View {
        ZStack {
            AppColors.backgroundAlt.ignoresSafeArea()

            CheckInBackground(
                mood: viewModel.chosenMood,
                valence: viewModel.chosenValence,
                dark: colorScheme == .dark
            )

            VStack(alignment: .leading, spacing: 22) {
                // Ultima tappa: la linea si riempie da dove era rimasta (tre quarti dopo il
                // cursore, metà il primo giorno, quando il cursore non c'è; piena se si è già
                // riempita nell'attesa).
                ProgressLine(progress: 1, from: viewModel.progressFrom)
                    .padding(.top, 16)

                VStack(alignment: .leading, spacing: 12) {
                    // Dopo due «Dammene un altro» ha già detto no a due proposte: le si passa la
                    // parola, senza giri (deciso da Daniele, 29 settembre 2026).
                    Text(viewModel.asksAfterRerolls ? "Allora dimmi tu." : "Su questo preferisco chiedere a te.")
                        .font(.app(35, weight: .medium, relativeTo: .title))
                        .fixedSize(horizontal: false, vertical: true)
                        .tracking(-1.3)
                        .foregroundStyle(AppColors.ink)

                    Text("Qual è il tuo obiettivo per oggi? Una cosa piccola, basta una riga.")
                        .font(.app(18, relativeTo: .body))
                        .foregroundStyle(AppColors.secondaryText(0.58))
                }

                TextEditor(text: $viewModel.typedGoal)
                    .font(.app(26, relativeTo: .title2))
                    .foregroundStyle(AppColors.ink)
                    .scrollContentBackground(.hidden)
                    .focused($isWriting)
                    .frame(maxHeight: .infinity)
                    // Anche incollando un testo lungo: si tiene solo quello che entra.
                    .onChange(of: viewModel.typedGoal) { _, newValue in
                        let limit = MorningCheckInViewModel.goalCharacterLimit
                        if newValue.count > limit {
                            viewModel.typedGoal = String(newValue.prefix(limit))
                        }
                    }
                    .overlay(alignment: .bottomTrailing) {
                        // Compare solo verso la fine, senza allarmi: un'informazione, non un errore.
                        let remaining = MorningCheckInViewModel.goalCharacterLimit - viewModel.typedGoal.count
                        if remaining <= 20 {
                            Text(remaining == 1 ? "Ancora 1 carattere" : "Ancora \(remaining) caratteri")
                                .font(.app(13))
                                .foregroundStyle(AppColors.smallText(0.42))
                                .padding(.bottom, 4)
                                .transition(.opacity)
                        }
                    }
                    .overlay(alignment: .topLeading) {
                        if viewModel.typedGoal.isEmpty {
                            Text("Scrivi qui")
                                .font(.app(26, relativeTo: .title2))
                                .foregroundStyle(AppColors.softText(0.32))
                                .padding(.top, 8)
                                .padding(.leading, 5)
                                .allowsHitTesting(false)
                        }
                    }

                VStack(alignment: .leading, spacing: 11) {
                    if showsSuggestions {
                        Text("OPPURE PRENDI UNO DI QUESTI")
                            .font(.app(11.5, weight: .medium))
                            .tracking(1.05)
                            .foregroundStyle(AppColors.smallText(0.42))

                        VStack(spacing: 8) {
                            ForEach(viewModel.suggestedGoals, id: \.self) { suggestion in
                                Button {
                                    Haptics.soft()
                                    onPickSuggested(suggestion)
                                } label: {
                                    // Le frasi possono andare su due righe: il campo di testo sopra
                                    // non deve schiacciarle fino a troncarle.
                                    Text(suggestion)
                                        .font(.app(17))
                                        .foregroundStyle(AppColors.secondaryText(0.76))
                                        .multilineTextAlignment(.leading)
                                        .fixedSize(horizontal: false, vertical: true)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .padding(.vertical, 16)
                                        .padding(.horizontal, 18)
                                        .background(
                                            RoundedRectangle(cornerRadius: 18)
                                                .fill(AppColors.surface(0.78))
                                        )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    PrimaryButton(title: "Tengo questo", isOn: viewModel.canKeepTypedGoal) {
                        Haptics.soft()
                        onKeep()
                    }
                        .disabled(!viewModel.canKeepTypedGoal)
                        .padding(.top, 4)
                }
                .animation(.easeInOut(duration: 0.35), value: showsSuggestions)
            }
            .padding(.horizontal, AppSpacing.screenHorizontal)
            .padding(.bottom, 44)
        }
    }
}
