import SwiftUI

/// 3a — il check-in del mattino: la domanda del giorno e un racconto, scritto o dettato.
/// I suggerimenti aiutano a cominciare. Il microfono è un'aggiunta al design consegnato.
struct MorningStoryView: View {
    @Bindable var viewModel: MorningCheckInViewModel
    let onSubmit: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @FocusState private var isWriting: Bool
    @State private var dictation = DictationController()

    private let prompts = ["Ho dormito poco", "Sono in ansia", "Va tutto bene", "Non ho voglia di niente"]

    private var dark: Bool { colorScheme == .dark }

    /// «Buongiorno, Daniele.» fino a mezzogiorno, poi «Ciao, Daniele.»: il check-in si può fare
    /// anche tardi. Senza nome, niente saluto, come prima.
    private var greeting: String? {
        guard let name = viewModel.userName else { return nil }
        let hour = Calendar.current.component(.hour, from: AppClock.shared.now)
        return hour < 12 ? "Buongiorno, \(name)." : "Ciao, \(name)."
    }

    /// Una macchia in alto: l'umore non si sa ancora, quindi è «non saprei», come nella pagina
    /// prima e al centro del cursore. La più chiara della famiglia. Solo nel chiaro.
    private var storyBlob: MoodBlob {
        let blob = MoodBlob(h: .leading(-70), v: .top(-40), width: 360, height: 210,
                            color: Color(hex: MoodPalette.family(.nonSaprei, dark: false).blobs[1]),
                            blur: 48, opacity: 0.55, drift: .a, duration: 28)
        return blob
    }

    var body: some View {
        ZStack {
            AppColors.backgroundAlt.ignoresSafeArea()

            // Al buio niente macchia: nero pulito, come le altre schermate dove l'umore non si
            // sa (7 novembre 2026, scelto da Daniele). Al buio sarebbe una luce dietro la domanda.
            if !dark {
                MoodBlobBackground(blobs: [storyBlob], blendMode: .multiply)
            }

            VStack(alignment: .leading, spacing: 22) {
                thinProgressBar
                    .padding(.top, 16)

                VStack(alignment: .leading, spacing: 8) {
                    // Il saluto col nome, se l'ha dato (passo 6): piccolo, la domanda resta lei.
                    if let greeting {
                        Text(greeting)
                            .font(.app(19, relativeTo: .title3))
                            .foregroundStyle(AppColors.secondaryText(0.6))
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    Text(viewModel.question.text)
                        .font(.app(37, weight: .medium, relativeTo: .title))
                        .tracking(-1.4)
                        .foregroundStyle(AppColors.ink)
                        .fixedSize(horizontal: false, vertical: true)
                }

                // Il campo si prende tutto lo spazio libero: il microfono sta nel suo angolo
                // in basso, subito sopra i suggerimenti.
                storyField

                // Come nel design: in fondo, sopra «Ho finito». Ogni tocco aggiunge al testo.
                VStack(alignment: .leading, spacing: 11) {
                    if dictation.state != .listening {
                        pillSection(title: "SE NON SAI DA DOVE PARTIRE") {
                            ForEach(prompts, id: \.self) { prompt in
                                pill(prompt) { append(prompt) }
                            }
                        }
                    }

                    PrimaryButton(title: "Ho finito", isOn: viewModel.canSubmitStory) {
                        dictation.stop()
                        Haptics.soft()
                        onSubmit()
                    }
                    .disabled(!viewModel.canSubmitStory)
                    .padding(.top, 6)
                }
            }
            .padding(.horizontal, AppSpacing.screenHorizontal)
            .padding(.bottom, 44)
        }
        .onDisappear { dictation.stop() }
    }

    // MARK: - Testo e dettatura

    private var storyField: some View {
        VStack(alignment: .leading, spacing: 10) {
            TextEditor(text: $viewModel.story)
                .font(.app(21, relativeTo: .title3))
                .foregroundStyle(AppColors.secondaryText(0.78))
                .scrollContentBackground(.hidden)
                .focused($isWriting)
                .frame(maxHeight: .infinity)
                .overlay(alignment: .topLeading) {
                    if viewModel.story.isEmpty {
                        Text(dictation.state == .listening ? "Ti ascolto…" : "Scrivi qui")
                            .font(.app(21, relativeTo: .title3))
                            .foregroundStyle(AppColors.softText(0.32))
                            .padding(.top, 8)
                            .padding(.leading, 5)
                            .allowsHitTesting(false)
                    }
                }
                .overlay(alignment: .bottomTrailing) {
                    // Senza trascrizione sul telefono il microfono non si mostra affatto:
                    // nessun ripiego su servizi remoti.
                    if dictation.isAvailable {
                        DictationButton(
                            dictation: dictation,
                            text: $viewModel.story,
                            onStart: { isWriting = false },
                            onDictated: { viewModel.usedDictation = true }
                        )
                    }
                }

            DictationHint(state: dictation.state)
        }
    }

    // MARK: - Pillole

    private func pillSection<Pills: View>(title: String, @ViewBuilder pills: () -> Pills) -> some View {
        VStack(alignment: .leading, spacing: 11) {
            Text(title)
                .font(.app(11.5, weight: .medium))
                .tracking(1.05)
                .foregroundStyle(AppColors.smallText(0.42))

            FlowLayout(horizontalSpacing: 8, verticalSpacing: 8) {
                pills()
            }
        }
    }

    private func pill(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.app(14.5))
                .foregroundStyle(AppColors.secondaryText(0.74))
                .padding(.vertical, 11)
                .padding(.horizontal, 16)
                .background(
                    Capsule().fill(AppColors.surface(0.8))
                )
        }
        .buttonStyle(.plain)
    }

    /// Il racconto è la prima tappa del mattino: la linea si allunga da zero a metà.
    private var thinProgressBar: some View {
        ProgressLine(progress: 0.5, from: 0)
    }

    private func append(_ prompt: String) {
        if viewModel.story.isEmpty {
            viewModel.story = prompt
        } else {
            viewModel.story += viewModel.story.hasSuffix(" ") ? prompt : " \(prompt)"
        }
    }
}
