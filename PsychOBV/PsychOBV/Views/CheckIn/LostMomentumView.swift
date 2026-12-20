import SwiftUI

/// Lo slancio perso, dentro «Cosa è successo?» (10b): la serie riparte da uno e le foglie cadono,
/// davanti alla persona (passo 3 di `piano-1.0.md`; decisioni di Daniele del 13 e 14 ottobre e
/// del 4 novembre 2026, tavola #8, pagina «Settimana e slancio»).
///
/// Quattro momenti: l'albero com'è; le foglie (e i boccioli dei giorni di riposo) si staccano una
/// alla volta, scendono ondeggiando e spariscono prima di toccare terra, pochi secondi e senza
/// suoni; restano tronco, rami e radici; poi le parole e «Vai avanti». La scena si guarda tutta:
/// il tasto arriva alla fine. Con «Riduci movimento» le foglie svaniscono sul posto.
///
/// Si apre solo quando c'erano foglie da far cadere, e mai al posto della pagina di supporto.
/// Le parole sono bozze, da far vedere alla psicologa.
struct LostMomentumView: View {
    /// L'albero di prima, con le foglie della serie che si è appena fermata.
    let tree: TreeGrowth.Tree
    /// Il record, che non si muove.
    let record: Int
    /// «Ieri», o quanti giorni sono passati: la stessa riga in alto di 10b.
    let dayLabel: String
    let onDone: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var start: Date?
    @State private var showsWords = false

    /// L'albero com'è, prima che cominci a cadere qualcosa.
    static let hold: TimeInterval = 0.9
    /// Le foglie che cadono.
    static let fall: TimeInterval = 3.2
    /// Restano tronco e rami, prima delle parole.
    static let after: TimeInterval = 0.5
    /// Con «Riduci movimento»: una dissolvenza.
    static let fade: TimeInterval = 1.2

    static let title = "Lo slancio si è fermato."
    static let paragraph = "Le foglie erano i tuoi giorni di fila, e sono cadute. Il tronco e i rami restano: sono tutto quello che hai costruito finora."
    static func recordLine(_ days: Int) -> String {
        "Il tuo record resta dov'è: \(days) \(days == 1 ? "giorno" : "giorni")."
    }

    private var fallDuration: TimeInterval { reduceMotion ? Self.fade : Self.fall }

    var body: some View {
        ZStack {
            AppColors.backgroundAlt.ignoresSafeArea()

            CheckInBackground(mood: nil, dark: colorScheme == .dark, screen: .evening, variant: "saltato")

            VStack(alignment: .leading, spacing: 0) {
                Text(dayLabel)
                    .textCase(.uppercase)
                    .font(.app(11.5, weight: .medium))
                    .tracking(1.05)
                    .foregroundStyle(AppColors.smallText(0.42))
                    .padding(.top, 16)

                // La pagina scorre solo se il testo grande non ci sta.
                ViewThatFits(in: .vertical) {
                    content
                    ScrollView(showsIndicators: false) { content }
                }

                if showsWords {
                    PrimaryButton(title: "Vado avanti") {
                        Haptics.soft()
                        onDone()
                    }
                    .transition(.opacity)
                }
            }
            .padding(.horizontal, AppSpacing.screenHorizontal)
            .padding(.bottom, 44)
        }
        .task {
            if start == nil { start = .now }
            try? await Task.sleep(for: .seconds(Self.hold + fallDuration + Self.after))
            withAnimation(.easeInOut(duration: 0.6)) { showsWords = true }
        }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 0) {
            scene
                .frame(maxWidth: 300)
                .frame(height: 272)
                .frame(maxWidth: .infinity)
                .padding(.top, 50)

            if showsWords {
                words
                    .padding(.top, 30)
                    .riseIn()
            }
            Spacer(minLength: 24)
        }
    }

    /// L'albero, che si spoglia col passare del tempo. Finita la caduta il tempo si ferma.
    private var scene: some View {
        TimelineView(.animation(minimumInterval: 1 / 60, paused: showsWords)) { timeline in
            TreeView(tree: tree, zoom: TreeView.growingZoom(pieces: tree.pieces), falling: progress(at: timeline.date))
        }
    }

    private func progress(at date: Date) -> Double {
        guard let start else { return 0 }
        let t = date.timeIntervalSince(start) - Self.hold
        return min(max(t / fallDuration, 0), 1)
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(Self.title)
                .font(.app(35, weight: .medium, relativeTo: .title))
                .tracking(-1.3)
                .foregroundStyle(AppColors.ink)
                .fixedSize(horizontal: false, vertical: true)

            Text(Self.paragraph)
                .font(.app(18, relativeTo: .body))
                .foregroundStyle(AppColors.secondaryText(0.58))
                .fixedSize(horizontal: false, vertical: true)

            Text(Self.recordLine(record))
                .font(.app(15, relativeTo: .callout))
                .foregroundStyle(AppColors.smallText(0.45))
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 4)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Quello che serve alla scena dello slancio perso: l'albero di prima e il record.
struct LostMomentum {
    let tree: TreeGrowth.Tree
    let record: Int
}
