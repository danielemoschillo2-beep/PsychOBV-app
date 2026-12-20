import SwiftUI

/// Il primo passo dopo «Prima di cominciare»: come vuole essere chiamata la persona (passo 6 di
/// `piano-1.0.md`, 14 novembre 2026). Facoltativo: va bene un soprannome, e «Preferisco di no»
/// resta sempre visibile. Il nome serve ai saluti di mattina e sera e al messaggio pronto; resta
/// sul telefono, cifrato, e non va mai nelle notifiche (si leggono anche a telefono bloccato).
struct NameStepView: View {
    @Bindable var viewModel: OnboardingViewModel
    @FocusState private var isFocused: Bool
    @State private var confirmSkip = false

    /// Un nome, non un racconto: oltre, i saluti andrebbero su tre righe.
    static let maxLength = 30

    private var hasName: Bool { viewModel.name.hasWrittenText }

    var body: some View {
        OnboardingStepScaffold(
            step: 0,
            total: viewModel.totalSteps,
            title: "Come vuoi che ti chiami?",
            subtitle: "Va bene anche un soprannome. Resta solo sul telefono.",
            content: {
                VStack(spacing: 14) {
                    TextField("Il tuo nome", text: $viewModel.name)
                        .font(.app(20, weight: .medium))
                        .textContentType(.givenName)
                        .textInputAutocapitalization(.words)
                        .autocorrectionDisabled()
                        .submitLabel(.next)
                        .focused($isFocused)
                        .onSubmit { if hasName { viewModel.advance() } }
                        .onChange(of: viewModel.name) { _, name in
                            if name.count > Self.maxLength { viewModel.name = String(name.prefix(Self.maxLength)) }
                        }
                }
                .padding(20)
                .background(AppColors.ink.opacity(0.03))
                .clipShape(RoundedRectangle(cornerRadius: AppSpacing.cardRadius))
            },
            primaryTitle: "Avanti",
            primaryEnabled: hasName,
            primaryAction: viewModel.advance,
            secondaryTitle: "Preferisco di no",
            secondaryAction: {
                // Con un nome già scritto si chiede prima di buttarlo via (issue #20).
                if hasName {
                    confirmSkip = true
                } else {
                    viewModel.skipName()
                }
            }
        )
        #if DEBUG
        // `-debugName "nome"`: il nome già scritto, per provare il passo senza tastiera.
        .onAppear {
            if viewModel.name.isEmpty, let name = UserDefaults.standard.string(forKey: "debugName") { viewModel.name = name }
        }
        #endif
        .confirmDiscard(
            isPresented: $confirmSkip,
            title: "Vai avanti senza nome?",
            message: "Il nome che hai scritto non verrà salvato. Puoi sempre aggiungerlo dalle impostazioni.",
            discardTitle: "Vado avanti senza",
            keepTitle: "Tengo il nome",
            onDiscard: viewModel.skipName
        )
    }
}
