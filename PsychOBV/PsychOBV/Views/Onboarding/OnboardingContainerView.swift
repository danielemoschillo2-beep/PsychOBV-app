import SwiftUI
import SwiftData

/// Orchestratore degli 8 passi di onboarding (7 senza persona di fiducia): il nome, poi 2a-2f, dopo «Prima di cominciare»
/// (l'app non sostituisce una terapia, fuori dai passi numerati). Chiama `onFinished` una sola volta,
/// dopo aver salvato il profilo, cosicché il chiamante (App/ContentView) possa
/// passare alla schermata successiva (Home reale in Fase 3, placeholder per ora).
struct OnboardingContainerView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var viewModel = OnboardingViewModel()
    let onFinished: () -> Void

    var body: some View {
        Group {
            if !viewModel.hasReadNotice {
                NotTherapyStepView { viewModel.hasReadNotice = true }
            } else {
                switch viewModel.step {
                case 0: NameStepView(viewModel: viewModel)
                case 1: MotivationStepView(viewModel: viewModel)
                case 2: FreeTimeStepView(viewModel: viewModel)
                case 3: InitialMoodStepView(viewModel: viewModel)
                case 4: PauseDayStepView(viewModel: viewModel)
                case 5: ReminderTimesStepView(viewModel: viewModel)
                case 6: TrustedContactStepView(viewModel: viewModel)
                default: PresetMessageStepView(viewModel: viewModel)
                }
            }
        }
        // Avanti il passo nuovo entra da destra; indietro quello di prima rientra da sinistra.
        .transition(.asymmetric(
            insertion: .opacity.combined(with: .offset(x: reduceMotion ? 0 : (viewModel.isGoingBack ? -24 : 24))),
            removal: .opacity.combined(with: .offset(x: reduceMotion ? 0 : (viewModel.isGoingBack ? 24 : -24)))
        ))
        .animation(.timingCurve(0.16, 0.84, 0.28, 1, duration: 0.5), value: viewModel.step)
        .animation(.timingCurve(0.16, 0.84, 0.28, 1, duration: 0.5), value: viewModel.hasReadNotice)
        .onChange(of: viewModel.isComplete) { _, isComplete in
            guard isComplete else { return }
            viewModel.save(context: modelContext)
            onFinished()
        }
    }
}
