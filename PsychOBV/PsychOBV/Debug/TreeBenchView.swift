#if DEBUG
import SwiftUI

/// Pannello di test, l'albero (issue #8): una storia finta che cresce giorno per giorno, da far
/// scorrere, disegnata con `TreeView` come nell'app, e il banco di prova con le regole controllate.
/// `-debugTreeSway YES` parte con le foglie che si muovono.
struct TreeBenchView: View {
    // `-debugTreeStory 0|1|2` e `-debugTreeDay N`: si parte su quella storia e quel giorno (tavole).
    @State private var scenario = min(max(UserDefaults.standard.integer(forKey: "debugTreeStory"), 0), 2)
    @State private var day = UserDefaults.standard.double(forKey: "debugTreeDay") > 0
        ? min(UserDefaults.standard.double(forKey: "debugTreeDay"), Double(TreeBench.days)) : 120
    @State private var showsSlots = false
    @State private var sways = UserDefaults.standard.bool(forKey: "debugTreeSway")
    @State private var results: [TreeBench.Result] = []
    @State private var running = false

    var body: some View {
        let shown = TreeGrowthSample.tree(scenario: scenario, days: Int(day))
        List {
            Section {
                Picker("Storia", selection: $scenario) {
                    ForEach(TreeBench.scenarios.indices, id: \.self) { i in
                        Text(TreeBench.scenarios[i].id).tag(i)
                    }
                }
                .pickerStyle(.segmented)
                TreeView(tree: shown.tree, sway: sways ? 1 : 0, showsSlots: showsSlots)
                    .frame(height: 360)
                    .listRowInsets(EdgeInsets())
                VStack(alignment: .leading, spacing: 4) {
                    Text("Giorno \(Int(day)) · \(shown.done) fatti · serie \(shown.streak) · "
                         + "\(shown.tree.leaves.count) foglie · \(shown.tree.buds.count) boccioli")
                        .font(.caption.monospaced())
                    Slider(value: $day, in: 1...Double(TreeBench.days), step: 1)
                }
                Toggle("Mostra i posti vuoti", isOn: $showsSlots)
                Toggle("Le foglie si muovono appena", isOn: $sways)
            } header: {
                Text(TreeBench.scenarios[scenario].title)
            } footer: {
                Text("Il legno cresce coi giorni fatti in tutto, un sesto di ramo al giorno; le foglie sono la serie di adesso, col colore di quel mattino. Quando la serie riparte cadono foglie e boccioli, e le foglie nuove tornano sui posti liberi di tutto l'albero. I cerchietti sono i boccioli dei giorni di riposo.")
            }

            Section {
                if results.isEmpty {
                    Button(running ? "Sto facendo crescere due anni…" : "Fai la prova") {
                        running = true
                        Task {
                            await Task.yield()
                            results = TreeBench.run()
                            running = false
                        }
                    }
                    .disabled(running)
                }
                ForEach(results, id: \.scenario.id) { result in
                    VStack(alignment: .leading, spacing: 4) {
                        Label(result.scenario.id, systemImage: result.passed ? "checkmark.circle.fill" : "xmark.circle.fill")
                            .foregroundStyle(result.passed ? .green : .red)
                        ForEach(result.lines, id: \.self) { Text($0).font(.caption) }
                        ForEach(result.failures, id: \.self) { Text($0).font(.caption).foregroundStyle(.red) }
                    }
                }
            } header: {
                Text("Il banco di prova")
            } footer: {
                Text("Due anni, un giorno alla volta, per tre storie. Ogni giorno: niente di quello che c'era si sposta; le foglie della serie restano dove sono, e quando la serie riparte cadono con i boccioli; i due lati pesano uguale. Alla fine si rifà tutto da capo: deve venire identico.")
            }
        }
        .navigationTitle("L'albero")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Le storie del banco, fatte crescere fino a un giorno. Tiene il legno più grande di ogni storia:
/// andando avanti si aggiungono solo i pezzi nuovi, tornando indietro se ne prende l'inizio.
@MainActor
enum TreeGrowthSample {
    struct Shown {
        let tree: TreeGrowth.Tree
        let done: Int
        let streak: Int
        /// La settimana dell'ultimo giorno (i giorni della storia cominciano di lunedì).
        let week: WeekStrip
        /// Il colore dell'ultimo giorno, se è fatto.
        let mood: MoodColor?
    }

    private static var growers: [Int: TreeGrowth.Grower] = [:]

    static func tree(scenario: Int, days: Int) -> Shown {
        var story = TreeBench.Story()
        var marks: [WeekStrip.Day] = []
        for d in 0..<days {
            let kind = TreeBench.scenarios[scenario].day(d)
            let before = story.streak
            let broke = story.live(d, kind)
            switch kind {
            case .done: marks.append(.done(TreeBench.mood(d)))
            case .rest: marks.append(.rest)
            // Saltato: lo scudo l'ha tenuto se la serie c'era e non si è rotta.
            case .missed: marks.append(before > 0 && !broke ? .shielded : .none)
            }
        }
        var grower = growers[scenario] ?? TreeGrowth.Grower(version: TreeGrowth.currentVersion)
        while grower.wood.slots.count < story.done { guard grower.addPiece() else { break } }
        growers[scenario] = grower
        let tree = TreeGrowth.tree(wood: grower.wood.prefix(story.done), series: story.series, version: grower.version)

        let today = max(days - 1, 0), todayIndex = today % 7
        let week = (0..<7).map { i -> WeekStrip.Day in
            let d = today - todayIndex + i
            return d <= today && d >= 0 && d < marks.count ? marks[d] : .none
        }
        var mood: MoodColor?
        if case .done(let m) = marks.last { mood = m }
        return Shown(tree: tree, done: story.done, streak: story.streak,
                     week: WeekStrip(days: week, todayIndex: todayIndex), mood: mood)
    }
}

#endif
