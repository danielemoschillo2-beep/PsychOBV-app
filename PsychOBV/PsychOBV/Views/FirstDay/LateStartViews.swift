import SwiftUI
import SwiftData

/// La sera dell'onboarding fatto tardi (issue #21): al posto del check-in del mattino, una
/// scelta. Una cosa piccola per domani, oppure cominciare già stasera con la riflessione della
/// sera. Chiama `onFinished` quando la scelta è fatta e si può andare alla Home.
///
/// Schermate **non presenti nel design consegnato**: copy di test.
struct LateStartFlowView: View {
    let user: User
    let onFinished: () -> Void

    @Environment(\.modelContext) private var modelContext

    private enum Step { case choice, tomorrowGoal, evening }
    @State private var step: Step = .choice

    var body: some View {
        Group {
            switch step {
            case .choice:
                LateStartView(
                    user: user,
                    onPlanTomorrow: { withAnimation(.easeInOut(duration: 0.45)) { step = .tomorrowGoal } },
                    onStartTonight: { withAnimation(.easeInOut(duration: 0.45)) { step = .evening } },
                    onSeeYouTomorrow: finish
                )
            case .tomorrowGoal:
                TomorrowGoalView(user: user, onDone: finish)
            case .evening:
                EveningCheckInContainerView(user: user, startsFromOnboardingMood: true, onFinished: finish)
            }
        }
        .transition(.opacity)
    }

    private func finish() {
        FirstDay.markLateStartHandled()
        // Stasera niente promemoria della sera: l'umore è appena stato chiesto.
        NotificationManager.cancelEvening(on: AppClock.shared.today)
        onFinished()
    }
}

// MARK: - La scelta

struct LateStartView: View {
    let user: User
    let onPlanTomorrow: () -> Void
    let onStartTonight: () -> Void
    /// Solo quando domani è il giorno libero: non si sceglie niente adesso.
    let onSeeYouTomorrow: () -> Void

    @Environment(\.colorScheme) private var colorScheme

    private var tomorrowIsFree: Bool { FirstDay.isTomorrowPauseDay(user: user) }

    var body: some View {
        ZStack {
            AppColors.backgroundAlt.ignoresSafeArea()

            // Il colore dell'onboarding prosegue qui, come nelle schermate di risposta del mattino.
            CheckInBackground(mood: user.initialMood, valence: user.initialMoodValue,
                              dark: colorScheme == .dark)

            VStack(alignment: .leading, spacing: 0) {
                Text("STASERA")
                    .font(.app(11.5, weight: .medium))
                    .tracking(1.05)
                    .foregroundStyle(AppColors.smallText(0.42))

                VStack(alignment: .leading, spacing: 22) {
                    Text("Per oggi è tardi per cominciare.")
                        .font(.app(37, weight: .medium, relativeTo: .title))
                        .tracking(-1.5)
                        .foregroundStyle(AppColors.ink)
                        .fixedSize(horizontal: false, vertical: true)

                    Text(tomorrowIsFree
                         ? "Non c'è fretta. Domani è il tuo giorno libero: domattina decidi tu se cominciare lo stesso."
                         : "Non c'è fretta. Scegliamo una cosa piccola per domani, e domattina la ritrovi.")
                        .font(.app(20, relativeTo: .body))
                        .foregroundStyle(AppColors.secondaryText(0.58))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)

                VStack(spacing: 11) {
                    if tomorrowIsFree {
                        PrimaryButton(title: "Va bene, a domani") {
                            Haptics.soft()
                            onSeeYouTomorrow()
                        }
                    } else {
                        PrimaryButton(title: "Scelgo una cosa per domani") {
                            Haptics.soft()
                            onPlanTomorrow()
                        }
                    }

                    // Per chi vuole cominciare subito: niente mattino, ma la sera.
                    Button {
                        Haptics.soft()
                        onStartTonight()
                    } label: {
                        VStack(spacing: 4) {
                            Text("Comincio già stasera")
                                .font(.app(17))
                                .foregroundStyle(AppColors.ink)
                            Text("Ti racconto com'è andata oggi.")
                                .font(.app(14))
                                .foregroundStyle(AppColors.smallText(0.5))
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 15)
                        .padding(.horizontal, 22)
                        .background(
                            RoundedRectangle(cornerRadius: AppSpacing.cardRadius)
                                .fill(AppColors.surface(0.62))
                        )
                    }
                    .buttonStyle(SoftCardStyle())
                }
            }
            .padding(.top, 74)
            .padding(.horizontal, AppSpacing.screenHorizontal)
            .padding(.bottom, 44)
        }
    }
}

// MARK: - Una cosa per domani

/// L'obiettivo per domani, scelto stasera. Come la 3d: si scrive, oppure si prende un esempio.
/// Domattina, dopo il check-in, l'app lo ripropone («Ieri sera avevi scelto…»).
struct TomorrowGoalView: View {
    let user: User
    let onDone: () -> Void

    @Environment(\.modelContext) private var modelContext
    @Environment(\.colorScheme) private var colorScheme
    @FocusState private var isWriting: Bool
    @State private var text = ""
    @State private var suggestions: [MorningEngine.Proposal] = []
    @State private var confirmLeave = false

    private let limit = MorningCheckInViewModel.goalCharacterLimit

    /// Come nella 3d: gli esempi spariscono mentre si scrive (issue #20).
    private var showsSuggestions: Bool { !suggestions.isEmpty && !text.hasWrittenText }

    var body: some View {
        ZStack {
            AppColors.backgroundAlt.ignoresSafeArea()

            CheckInBackground(mood: user.initialMood, valence: user.initialMoodValue,
                              dark: colorScheme == .dark)

            VStack(alignment: .leading, spacing: 22) {
                VStack(alignment: .leading, spacing: 12) {
                    Text("PER DOMANI")
                        .font(.app(11.5, weight: .medium))
                        .tracking(1.05)
                        .foregroundStyle(AppColors.smallText(0.42))

                    Text("Una cosa piccola per domani.")
                        .font(.app(35, weight: .medium, relativeTo: .title))
                        .tracking(-1.3)
                        .foregroundStyle(AppColors.ink)
                        .fixedSize(horizontal: false, vertical: true)

                    Text("Scrivila tu, o prendine una di queste. Domattina la ritrovi.")
                        .font(.app(18, relativeTo: .body))
                        .foregroundStyle(AppColors.secondaryText(0.58))
                        // Col testo grande il campo sotto la schiacciava a una riga, tagliata.
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.top, 16)

                TextEditor(text: $text)
                    .font(.app(26, relativeTo: .title2))
                    .foregroundStyle(AppColors.ink)
                    .scrollContentBackground(.hidden)
                    .focused($isWriting)
                    .frame(maxHeight: .infinity)
                    .onChange(of: text) { _, newValue in
                        if newValue.count > limit { text = String(newValue.prefix(limit)) }
                    }
                    .overlay(alignment: .bottomTrailing) {
                        let remaining = limit - text.count
                        if remaining <= 20 {
                            Text(remaining == 1 ? "Ancora 1 carattere" : "Ancora \(remaining) caratteri")
                                .font(.app(13))
                                .foregroundStyle(AppColors.smallText(0.42))
                                .padding(.bottom, 4)
                        }
                    }
                    .overlay(alignment: .topLeading) {
                        if text.isEmpty {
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
                        Text("OPPURE PRENDI UNA DI QUESTE")
                            .font(.app(11.5, weight: .medium))
                            .tracking(1.05)
                            .foregroundStyle(AppColors.smallText(0.42))

                        VStack(spacing: 8) {
                            ForEach(suggestions, id: \.phrase.id) { suggestion in
                                Button {
                                    Haptics.soft()
                                    plan(suggestion.text, templateID: suggestion.phrase.uuid)
                                } label: {
                                    Text(suggestion.text)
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

                    VStack(spacing: 4) {
                        PrimaryButton(title: "Tengo questa", isOn: text.hasWrittenText) {
                            isWriting = false
                            Haptics.soft()
                            plan(text.trimmingCharacters(in: .whitespacesAndNewlines), templateID: nil)
                        }
                        .disabled(!text.hasWrittenText)

                        SecondaryTextButton(title: "Decido domani mattina") {
                            isWriting = false
                            if text.hasWrittenText { confirmLeave = true } else { onDone() }
                        }
                    }
                    .padding(.top, 4)
                }
                .animation(.easeInOut(duration: 0.35), value: showsSuggestions)
            }
            .padding(.horizontal, AppSpacing.screenHorizontal)
            .padding(.bottom, 44)
        }
        .confirmDiscard(
            isPresented: $confirmLeave,
            title: "Decidi domani?",
            message: "Quello che hai scritto non verrà salvato.",
            discardTitle: "Decido domani",
            keepTitle: "Continua a scrivere",
            onDiscard: onDone
        )
        .onAppear(perform: loadSuggestions)
    }

    /// Gli esempi del motore per domattina (Fase 9): gli stessi del primo obiettivo.
    private func loadSuggestions() {
        guard suggestions.isEmpty else { return }
        suggestions = FirstDay.tomorrowExamples(user: user, context: modelContext)
    }

    private func plan(_ goal: String, templateID: UUID?) {
        FirstDay.planTomorrow(goal, templateID: templateID, user: user, context: modelContext)
        onDone()
    }
}
