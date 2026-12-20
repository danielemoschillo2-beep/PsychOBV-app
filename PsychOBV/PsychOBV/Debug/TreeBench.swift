#if DEBUG
import Foundation

/// Il banco di prova dell'albero (issue #8): fa crescere tre storie finte per due anni, un giorno
/// alla volta, e ogni giorno controlla le regole che Daniele ha chiesto:
/// - **niente si sposta**: tutti i tratti di ieri sono identici oggi (quello che cresce si allunga e
///   basta), i posti delle foglie e le radici di ieri anche; il tronco può solo alzarsi;
/// - **le foglie della serie restano dove sono**, e quando la serie riparte cadono tutte, **e con
///   loro i boccioli**;
/// - **i due lati pesano uguale** (14 ottobre: niente rami che sporgono da una parte sola);
/// - **stessa storia, stesso albero**: alla fine si rifà tutto da capo e deve venire identico.
///
/// Il resoconto si legge nel pannello di test («L'albero») o, con `-debugTreeBench YES`, in
/// `Documents/banco-albero.txt`.
enum TreeBench {
    enum Kind { case done, rest, missed }

    struct Scenario {
        let id: String
        let title: String
        let day: (Int) -> Kind
    }

    static let days = 730

    static let scenarios: [Scenario] = [
        Scenario(id: "costante", title: "Fatto ogni giorno, la domenica libera") { d in
            d % 7 == 6 ? .rest : .done
        },
        Scenario(id: "salti", title: "Fatto quasi sempre; ogni sei settimane due giorni saltati") { d in
            if d % 7 == 6 { return .rest }
            return d % 41 == 17 || d % 41 == 18 ? .missed : .done
        },
        Scenario(id: "discontinua", title: "A periodi: settimane piene, giorni saltati, giornate piene") { d in
            var r = TreeGrowth.Noise(seed: TreeGrowth.Noise.mix(7, UInt64(d), 0xBE7C))
            let x = r.unit()
            let good = (d / 30) % 3 != 2
            if x < (good ? 0.8 : 0.45) { return .done }
            return x < (good ? 0.88 : 0.6) ? .rest : .missed
        },
    ]

    /// Il colore di un mattino finto: una settimana non è uguale all'altra.
    static func mood(_ d: Int) -> MoodColor {
        var r = TreeGrowth.Noise(seed: TreeGrowth.Noise.mix(11, UInt64(d), 0xC0))
        let x = r.unit()
        return x < 0.45 ? .leggero : x < 0.7 ? .nonSaprei : x < 0.92 ? .pesante : .pieno
    }

    /// Una storia giorno per giorno: i giorni fatti in tutto e la serie di adesso. Lo scudo, uno a
    /// settimana, tiene la serie per un giorno saltato; altrimenti la serie riparte da uno.
    struct Story {
        var done = 0
        var streak = 0
        var series: [TreeGrowth.SeriesDay] = []
        private var shieldWeek = -1

        /// `true` se oggi la serie si è rotta.
        mutating func live(_ d: Int, _ kind: Kind) -> Bool {
            switch kind {
            case .done:
                done += 1
                streak += 1
                series.append(.done(TreeBench.mood(d)))
            case .rest:
                if streak > 0 { series.append(.rest) }
            case .missed:
                guard streak > 0 else { return false }
                if shieldWeek != d / 7 {
                    shieldWeek = d / 7
                } else {
                    streak = 0
                    series = []
                    return true
                }
            }
            return false
        }
    }

    struct Result {
        let scenario: Scenario
        let lines: [String]
        let failures: [String]
        var passed: Bool { failures.isEmpty }
    }

    static func run() -> [Result] { scenarios.map { run($0) } }

    /// Quanto pesa un lato più dell'altro, da -1 (tutto a sinistra) a 1 (tutto a destra): ogni
    /// tratto conta per la sua lunghezza che si vede e per quanto sta lontano dal centro.
    static func balance(_ tree: TreeGrowth.Tree) -> Double {
        var left = 0.0, right = 0.0
        for (s, f) in zip(tree.segments, tree.fractions) {
            let x = s.point(f / 2).x
            if x < 0 { left += -x * f } else { right += x * f }
        }
        return (right - left) / max(left + right, 1e-9)
    }

    /// Da quanti pezzi si controlla l'equilibrio (prima c'è quasi solo il fusto), e quanto è il
    /// massimo. Il generatore della tavola, giorno per giorno, non va oltre il 6,4%.
    static let balanceFrom = 45
    static let balanceLimit = 0.1

    static func run(_ scenario: Scenario) -> Result {
        var failures: [String] = []
        func fail(_ text: String) { if failures.count < 12 { failures.append(text) } }

        var grower = TreeGrowth.Grower(version: TreeGrowth.currentVersion)
        var story = Story()
        var previous: TreeGrowth.Tree?
        var worstBalance = 0.0, worstAt = 0
        var slowest = 0.0, breaks = 0
        let start = Date()

        for d in 0..<days {
            let kind = scenario.day(d)
            let broke = story.live(d, kind)
            if broke { breaks += 1 }
            if kind == .done {
                let t0 = Date()
                grower.addPiece()
                slowest = max(slowest, Date().timeIntervalSince(t0))
            }
            let tree = TreeGrowth.tree(wood: grower.wood, series: story.series, version: grower.version)

            if tree.pieces >= balanceFrom {
                let b = balance(tree)
                if abs(b) > worstBalance { worstBalance = abs(b); worstAt = tree.pieces }
                if abs(b) > balanceLimit {
                    fail("giorno \(d + 1): un lato pesa più dell'altro (\(String(format: "%+.0f%%", b * 100)))")
                }
            }

            if let p = previous {
                // Niente si sposta: i tratti di ieri sono gli stessi, e quello che cresce si allunga.
                if Array(tree.segments.prefix(p.segments.count)) != p.segments { fail("giorno \(d + 1): un ramo si è spostato") }
                if zip(tree.fractions, p.fractions).contains(where: { $0 < $1 }) { fail("giorno \(d + 1): un ramo si è accorciato") }
                if Array(tree.slots.prefix(p.slots.count)) != p.slots { fail("giorno \(d + 1): il posto di una foglia si è spostato") }
                if tree.trunkHeight < p.trunkHeight { fail("giorno \(d + 1): il tronco si è abbassato") }
                if tree.trunkWidth < p.trunkWidth { fail("giorno \(d + 1): il tronco si è assottigliato") }
                let roots = Dictionary(uniqueKeysWithValues: tree.roots.map { ($0.id, $0) })
                for r in p.roots {
                    guard let now = roots[r.id], Array(now.points.prefix(r.points.count)) == r.points else {
                        fail("giorno \(d + 1): la radice \(r.id) si è spostata o è sparita")
                        continue
                    }
                }
                // Le foglie e i boccioli della serie.
                if broke {
                    if !tree.leaves.isEmpty { fail("giorno \(d + 1): la serie si è rotta ma le foglie sono rimaste") }
                    if !tree.buds.isEmpty { fail("giorno \(d + 1): la serie si è rotta ma i boccioli sono rimasti") }
                } else if Array(tree.leaves.prefix(p.leaves.count)) != p.leaves {
                    fail("giorno \(d + 1): una foglia della serie si è spostata")
                } else if !Array(tree.buds).starts(with: p.buds) {
                    fail("giorno \(d + 1): un bocciolo si è spostato")
                }
            }
            if tree.leaves.count != story.streak { fail("giorno \(d + 1): \(tree.leaves.count) foglie con la serie a \(story.streak)") }
            if Set(tree.leaves.map(\.slot)).count != tree.leaves.count { fail("giorno \(d + 1): due foglie sullo stesso posto") }
            if tree.slots.count != story.done { fail("giorno \(d + 1): \(tree.slots.count) posti con \(story.done) giorni fatti") }
            previous = tree
        }
        let grown = Date().timeIntervalSince(start)

        // Stessa storia, stesso albero: da capo, e anche dal legno che usa l'app.
        let t0 = Date()
        var again = TreeGrowth.Grower(version: TreeGrowth.currentVersion)
        for _ in 0..<story.done { again.addPiece() }
        let rebuild = Date().timeIntervalSince(t0)
        if again.wood.segments != grower.wood.segments || again.wood.slots != grower.wood.slots
            || again.wood.grown != grower.wood.grown {
            fail("rifatto da capo, l'albero viene diverso")
        }
        let shared = TreeGrowth.wood(pieces: story.done)
        if shared.segments != grower.wood.segments || shared.slots != grower.wood.slots || shared.grown != grower.wood.grown {
            fail("il legno dell'app è diverso da quello del banco")
        }
        // E un albero più piccolo è l'inizio di questo.
        let half = grower.wood.prefix(story.done / 2)
        var small = TreeGrowth.Grower(version: TreeGrowth.currentVersion)
        for _ in 0..<(story.done / 2) { small.addPiece() }
        if half.segments != small.wood.segments || half.slots != small.wood.slots || half.grown != small.wood.grown {
            fail("l'albero di metà strada non è l'inizio di quello di adesso")
        }

        let last = previous
        let ms = { (t: Double) in String(format: "%.0f ms", t * 1000) }
        let lines = [
            "\(days) giorni: \(story.done) fatti, \(breaks) volte la serie è ripartita, serie finale \(story.streak)",
            "Albero: \(grower.wood.segments.count) tratti, \(last?.leaves.count ?? 0) foglie, \(last?.buds.count ?? 0) boccioli, "
                + "\(last?.roots.count ?? 0) radici, tronco \(String(format: "%.1f", last?.trunkHeight ?? 0))",
            "Equilibrio: al peggio un lato pesa il \(String(format: "%.1f%%", worstBalance * 100)) più dell'altro "
                + "(a \(worstAt) giorni fatti), alla fine il \(String(format: "%.1f%%", abs(last.map { balance($0) } ?? 0) * 100))",
            "Tempo: due anni giorno per giorno \(ms(grown)), il giorno più lento \(ms(slowest)), da capo \(ms(rebuild))",
        ]
        return Result(scenario: scenario, lines: lines, failures: failures)
    }

    static func report() -> [String] {
        let results = run()
        var lines = ["BANCO DI PROVA DELL'ALBERO", "",
                     "Storie: \(results.filter(\.passed).count) su \(results.count) senza errori", ""]
        for r in results {
            lines.append("\(r.passed ? "✓" : "✗") \(r.scenario.id) — \(r.scenario.title)")
            lines += r.lines.map { "    · \($0)" }
            lines += r.failures.map { "    ✗ \($0)" }
            lines.append("")
        }
        return lines
    }

    static let fileName = "banco-albero.txt"

    static func write(_ lines: [String]) {
        guard let folder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else { return }
        try? lines.joined(separator: "\n").write(to: folder.appendingPathComponent(fileName), atomically: true, encoding: .utf8)
    }
}
#endif
