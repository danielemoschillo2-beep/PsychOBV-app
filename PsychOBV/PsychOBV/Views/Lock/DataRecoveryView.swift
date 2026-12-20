import SwiftUI

/// Quando i dati non si aprono (passo 5 di `piano-1.0.md`, scelte di Daniele a pop-up, 4 novembre
/// 2026): al posto dell'app che si chiude a ogni avvio, una schermata che dice cosa succede e cosa
/// si può fare. «Riprova» riapre; «Ricomincia da capo», dopo una conferma, riporta all'inizio e
/// mette da parte i dati di prima senza cancellarli (`DataController.startOver()`).
///
/// «Esporta» non c'è: se il database non si apre, l'app non riesce a leggere niente.
/// Il blocco dell'app vale anche qui: ricominciare è una scelta grossa, e la fa chi ha il codice.
struct DataRecoveryView: View {
    let onRetry: () -> Bool
    let onStartOver: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @State private var confirmStartOver = false
    /// «Riprova» non è bastato: una riga lo dice, così il tocco non sembra andato a vuoto.
    @State private var stillClosed = false

    static let title = "Non riesco ad aprire i tuoi dati."
    static let paragraphs = [
        "Sono ancora su questo telefono: non ho cancellato niente. Può succedere dopo un aggiornamento.",
        "Prova a riaprire. Se non basta, puoi ricominciare da capo: quello che c'era resta da parte, non lo butto.",
    ]

    var body: some View {
        ZStack {
            AppColors.backgroundAlt.ignoresSafeArea()

            CheckInBackground(mood: nil, dark: colorScheme == .dark, variant: "avviso")

            VStack(alignment: .leading, spacing: 0) {
                Spacer(minLength: 24)

                // Con il testo grande può non stare: allora scorre, come «Prima di cominciare».
                ViewThatFits(in: .vertical) {
                    text
                    ScrollView(showsIndicators: false) {
                        text.padding(.bottom, 48)
                    }
                }

                Spacer(minLength: 24)

                VStack(spacing: 4) {
                    if stillClosed {
                        Text("Non si apre ancora.")
                            .font(.app(16, relativeTo: .callout))
                            .foregroundStyle(AppColors.smallText(0.55))
                            .frame(maxWidth: .infinity)
                            .padding(.bottom, 10)
                            .transition(.opacity)
                    }
                    PrimaryButton(title: "Riprova") {
                        Haptics.soft()
                        let opened = onRetry()
                        withAnimation(.easeInOut(duration: 0.3)) { stillClosed = !opened }
                    }
                    SecondaryTextButton(title: "Ricomincia da capo") {
                        confirmStartOver = true
                    }
                }
            }
            .padding(.horizontal, AppSpacing.screenHorizontal)
            .padding(.bottom, 44)
        }
        .alert("Ricominciare da capo?", isPresented: $confirmStartOver) {
            Button("Annulla", role: .cancel) {}
            Button("Ricomincia", action: onStartOver)
        } message: {
            Text("Ritorni all'inizio, come la prima volta. Quello che c'era resta da parte su questo telefono, cifrato.")
        }
    }

    private var text: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text(Self.title)
                .font(.app(35, weight: .medium, relativeTo: .title))
                .tracking(-1.3)
                .foregroundStyle(AppColors.ink)
                .fixedSize(horizontal: false, vertical: true)

            ForEach(Self.paragraphs, id: \.self) { paragraph in
                Text(paragraph)
                    .font(.app(19, relativeTo: .body))
                    .foregroundStyle(AppColors.secondaryText(0.68))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
