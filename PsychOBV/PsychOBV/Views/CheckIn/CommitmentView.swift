import SwiftUI

/// «Oggi c'è già» (Fase 9, passo 7): nel racconto c'è un impegno importante, un esame, un
/// colloquio, e l'app non ne aggiunge un altro. L'impegno diventa l'obiettivo del giorno e conta
/// per la serie: «Fatto» vorrà dire esserci stati, non esserci riusciti (algoritmo.md, sezione 2).
///
/// Stesso impianto della 3c, di cui è una variante: la linea piena in alto, la frase che emerge
/// parola per parola, i tasti in fondo.
struct CommitmentView: View {
    /// Il nome dell'impegno, dal dizionario: «l'esame», «il ripasso», «la presentazione».
    let name: String
    var mood: MoodColor? = nil
    var valence: Double? = nil
    /// Da dove si riempie la linea: tre quarti dopo il cursore, metà il primo giorno.
    var progressFrom: Double = 0.75
    let onAccept: () -> Void
    /// «Preferisco un altro obiettivo»: il solito giro (3c o 3d), al posto dell'impegno.
    let onAnother: () -> Void

    @Environment(\.colorScheme) private var colorScheme

    /// Come si scrive nella Home: «L'esame. Basta quello.» (deciso da Daniele, 29 settembre 2026).
    static func goalText(for name: String) -> String {
        name.prefix(1).uppercased() + name.dropFirst() + ". Basta quello."
    }

    var body: some View {
        ZStack {
            AppColors.backgroundAlt.ignoresSafeArea()

            CheckInBackground(mood: mood, valence: valence, dark: colorScheme == .dark)

            VStack(alignment: .leading, spacing: 22) {
                ProgressLine(progress: 1, from: progressFrom)
                    .padding(.top, 16)

                VStack(alignment: .leading, spacing: 18) {
                    Text("OGGI C'È GIÀ")
                        .font(.app(11.5, weight: .medium))
                        .tracking(1.05)
                        .foregroundStyle(AppColors.smallText(0.42))

                    WordInText(text: "Oggi l'obiettivo ce l'hai già: \(name). Basta quello.", size: 38)
                        .id(name)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)

                VStack(spacing: 11) {
                    PrimaryButton(title: "Va bene") {
                        Haptics.soft()
                        onAccept()
                    }
                    SecondaryTextButton(title: "Preferisco un altro obiettivo", action: onAnother)
                }
                .riseIn()
            }
            .padding(.horizontal, AppSpacing.screenHorizontal)
            .padding(.bottom, 44)
        }
    }
}
