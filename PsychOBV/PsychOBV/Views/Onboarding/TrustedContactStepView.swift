import SwiftUI

/// 2e — Persona di fiducia. Il mockup mostra una card di esempio già compilata ("Marta");
/// qui sono due campi di testo reali, perché è il primo passo dove l'utente scrive un dato.
struct TrustedContactStepView: View {
    @Bindable var viewModel: OnboardingViewModel
    @FocusState private var focusedField: Field?
    @State private var confirmSkip = false

    private enum Field { case name, relation }

    /// Col nome, e non «le»: la persona di fiducia può essere chiunque.
    private var note: String {
        let name = viewModel.trustedContactName.trimmingCharacters(in: .whitespaces)
        let who = name.isEmpty ? "Per ora non arriva niente a nessuno." : "Per ora a \(name) non arriva niente."
        return who + " Serve solo se un giorno vuoi mandare un messaggio da qui."
    }

    var body: some View {
        OnboardingStepScaffold(
            step: 6,
            total: viewModel.totalSteps,
            title: "Chi vuoi accanto, se una giornata va male?",
            subtitle: "Un nome solo. Puoi cambiarlo quando vuoi.",
            content: {
                VStack(alignment: .leading, spacing: 12) {
                    VStack(spacing: 14) {
                        TextField("Nome", text: $viewModel.trustedContactName)
                            .font(.app(20, weight: .medium))
                            .focused($focusedField, equals: .name)

                        Divider().opacity(0.3)

                        TextField("Chi è per te (es. sorella, amico)", text: $viewModel.trustedContactRelation)
                            .font(.app(16))
                            .focused($focusedField, equals: .relation)
                        Divider().opacity(0.3)
                        TrustedPhoneRow(name: $viewModel.trustedContactName, phone: $viewModel.trustedContactPhone)
                    }
                    .padding(20)
                    .background(AppColors.ink.opacity(0.03))
                    .clipShape(RoundedRectangle(cornerRadius: AppSpacing.cardRadius))

                    Text(note)
                        .font(.app(15, relativeTo: .footnote))
                        .foregroundStyle(AppColors.smallText(0.45))
                        .padding(.horizontal, 2)
                }
            },
            primaryTitle: "Avanti",
            primaryEnabled: !viewModel.trustedContactName.trimmingCharacters(in: .whitespaces).isEmpty,
            primaryAction: viewModel.advance,
            secondaryTitle: "Non ho nessuno da mettere",
            secondaryAction: {
                // Con un nome già scritto si chiede prima (issue #20).
                if viewModel.trustedContactName.hasWrittenText {
                    confirmSkip = true
                } else {
                    viewModel.skipTrustedContact()
                }
            },
            onBack: viewModel.goBack
        )
        .confirmDiscard(
            isPresented: $confirmSkip,
            title: "Non metti nessuno?",
            message: "Il nome che hai scritto non verrà salvato. Puoi sempre aggiungerlo dalle impostazioni.",
            discardTitle: "Non metto nessuno",
            keepTitle: "Tengo il nome",
            onDiscard: viewModel.skipTrustedContact
        )
    }
}
