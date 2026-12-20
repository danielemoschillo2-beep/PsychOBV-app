import SwiftUI

/// 3c — l'algoritmo ha capito e scrive lui l'obiettivo.
/// Prima l'attesa (tre punti + «Sto leggendo quello che hai scritto»), poi le parole che
/// emergono una a una dal blur. L'attesa viene prima di tutte le risposte del motore, tranne
/// il supporto e il fatto grave: se la risposta non è la 3c, dopo l'attesa cambia schermata.
struct GoalByAppView: View {
    @Bindable var viewModel: MorningCheckInViewModel
    let isThinking: Bool
    let onKeep: () -> Void
    let onAnother: () -> Void

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        ZStack {
            AppColors.backgroundAlt.ignoresSafeArea()

            // Il colore scelto sul cursore prosegue qui: l'app risponde dentro quel colore.
            CheckInBackground(
                mood: viewModel.chosenMood,
                valence: viewModel.chosenValence,
                dark: colorScheme == .dark
            )

            VStack(alignment: .leading, spacing: 22) {
                fullProgressBar
                    .padding(.top, 16)

                if isThinking {
                    VStack(alignment: .leading, spacing: 26) {
                        PulsingDots(color: MoodPalette.dot(viewModel.chosenMood ?? .nonSaprei))
                        Text("Sto leggendo quello che hai scritto.")
                            .font(.app(27, relativeTo: .title2))
                            .fixedSize(horizontal: false, vertical: true)
                            .tracking(-0.7)
                            .foregroundStyle(AppColors.secondaryText(0.6))
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                    .transition(.opacity)
                } else {
                    VStack(alignment: .leading, spacing: 18) {
                        // L'obiettivo scelto la sera prima (onboarding fatto tardi, #21); la giornata
                        // piena dopo un periodo tranquillo (Fase 9): la schermata lo riconosce.
                        Text(viewModel.proposesPlanned ? "IERI SERA AVEVI SCELTO"
                             : viewModel.proposesForFullDay ? "OGGI È PIENA" : "ALLORA FACCIAMO COSÌ")
                            .font(.app(11.5, weight: .medium))
                            .tracking(1.05)
                            .foregroundStyle(AppColors.smallText(0.42))

                        if let goal = viewModel.proposedGoal {
                            WordInText(text: goal)
                                .id(goal)   // rigioca l'animazione quando l'obiettivo cambia
                        }

                        if viewModel.proposesForFullDay {
                            Text("Una cosa sola, piccolissima. Il resto può aspettare.")
                                .font(.app(20, relativeTo: .body))
                                .foregroundStyle(AppColors.secondaryText(0.58))
                                .fixedSize(horizontal: false, vertical: true)
                                .riseIn()
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)

                    VStack(spacing: 11) {
                        PrimaryButton(title: "Va bene, lo tengo") {
                            Haptics.soft()
                            onKeep()
                        }

                        Button(action: onAnother) {
                            Text(viewModel.proposesPlanned ? "Ne scelgo un altro" : "Dammene un altro")
                                .font(.app(16))
                                .foregroundStyle(AppColors.smallText(0.55))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 17)
                                .padding(.horizontal, 22)
                        }
                        .buttonStyle(.plain)
                    }
                    .riseIn()
                }
            }
            .padding(.horizontal, AppSpacing.screenHorizontal)
            .padding(.bottom, 44)
        }
    }

    /// Ultima tappa: la linea si riempie da dove era rimasta (tre quarti dopo il cursore,
    /// metà il primo giorno, quando il cursore non c'è; piena se si è riempita nell'attesa).
    private var fullProgressBar: some View {
        ProgressLine(progress: 1, from: viewModel.progressFrom)
    }
}
