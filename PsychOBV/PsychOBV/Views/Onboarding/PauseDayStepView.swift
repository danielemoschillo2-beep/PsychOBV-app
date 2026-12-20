import SwiftUI

/// 2d — Giorno di pausa. Eredita il colore scelto in 2c (design system) — stesse macchie,
/// più tenui (il file di design usa opacità ridotte qui rispetto a 2c; approssimato con .7).
///
/// Sette cerchi in fila, come la riga dei giorni del calendario: si sceglie con un tocco,
/// senza scorrere (issue #10, settembre 2026 — prima erano sette schede in colonna).
/// Sotto compare il nome per esteso, così i due «M» non si confondono.
struct PauseDayStepView: View {
    @Bindable var viewModel: OnboardingViewModel
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        ZStack {
            if let mood = viewModel.mood {
                MoodBlobBackground.forOnboardingMood(mood, dark: colorScheme == .dark)
                    .opacity(0.7)
            }

            content
        }
        .background(AppColors.backgroundAlt)
    }

    private var content: some View {
        OnboardingStepScaffold(
            step: 4,
            total: viewModel.totalSteps,
            title: "Che giorno ti tieni libero?",
            subtitle: "Un giorno alla settimana senza niente da fare. Non conta come giorno saltato.",
            content: {
                WeekdayPicker(selection: $viewModel.pauseDay)
                    .padding(.top, 12)
            },
            // Nel design questo pulsante dice "Iniziamo" (fine del flusso a 4 passi).
            // Qui il flusso continua con persona di fiducia/messaggio, quindi resta "Avanti";
            // "Iniziamo"/chiusura reale è sull'ultimo passo effettivo (2f o lo skip di 2e).
            primaryTitle: "Avanti",
            primaryEnabled: viewModel.canAdvance,
            primaryAction: viewModel.advance,
            background: .clear,
            onBack: viewModel.goBack
        )
    }
}
