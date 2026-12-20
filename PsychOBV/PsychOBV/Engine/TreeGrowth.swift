import Foundation

/// L'albero (issue #8, ottobre 2026): come è fatto l'albero di una persona. Solo la logica: lo
/// disegna `TreeView`.
///
/// **Le foglie sono lo slancio, il legno è quello che hai costruito** (Daniele, 13 ottobre):
/// - il **legno** (rami, radici, tronco) cresce con i giorni fatti in tutto e non torna mai indietro.
///   Ogni «Fatto» aggiunge un **pezzo**: un sesto di tratto di ramo e il **posto** di una foglia;
/// - le **foglie** sono la serie di adesso, una per giorno fatto della serie, del colore di quel mattino;
/// - quando la serie riparte da uno cadono le foglie **e i boccioli**; le foglie nuove tornano sui
///   posti liberi di tutto l'albero, come in primavera (sotto, `leafSlots`);
/// - un giorno di riposo dentro la serie (giorno libero, giornata piena) lascia un **bocciolo**
///   chiuso alla base della foglia del giorno fatto prima. Due di fila, un bocciolo solo.
///
/// La forma è quella delle «Radici, più vere» della tavola, bilanciata (14 ottobre). Il modello è
/// `tavole/albero-8/gen11.py`: stesse regole e stessi numeri, quindi lo stesso albero.
/// - Il fusto cresce da solo per tre tratti, poi i **rami grandi nascono a coppie**, uno a sinistra
///   e uno a destra, a mezzo tratto di altezza l'uno dall'altro; più tardi i rametti, a coppie anche
///   loro.
/// - Una coppia cresce insieme: **un giorno a sinistra, il giorno dopo a destra**.
/// - Ogni ramo ha una lunghezza da raggiungere (quelli in basso più lunghi): cresce sempre il ramo
///   più indietro, così a ogni età la chioma ha la stessa forma tonda, solo più piccola. Quando
///   sono tutti arrivati, tutte le lunghezze crescono di un tratto.
/// - Il fusto torna piano verso il centro, e in una coppia il tratto nuovo dalla parte più leggera
///   viene un po' più lungo: i due lati pesano uguale a ogni età.
/// - Le foglie si possono toccare (Daniele, 14 ottobre: «se c'è bisogno di far toccare le foglie,
///   facciamolo»).
///
/// Le regole che non si toccano:
/// - **l'albero di domani è quello di oggi più il pezzo nuovo**: ogni tratto è una curva decisa
///   quando nasce, e mentre cresce se ne vede un pezzo più lungo; i posti delle foglie stanno a
///   distanza fissa dall'inizio del tratto. Il tronco cresce dal basso, si ingrossa e porta su la
///   chioma tutta intera: dentro la chioma niente si sposta;
/// - **stessa storia, stesso albero**: nessun caso, solo numeri ripetibili;
/// - **una versione**: ogni profilo si ricorda con quale versione delle regole è nato il suo albero
///   (`User.treeVersion`). Una regola nuova vale per gli alberi nuovi; quelli che ci sono restano
///   come sono. Per cambiare una regola si fa una versione nuova, non si tocca la vecchia.
///
/// Le misure sono in unità dell'albero: una foglia è lunga circa 7. Le `y` crescono verso il basso,
/// come sullo schermo; la chioma ha l'origine in cima al tronco.
enum TreeGrowth {
    /// La versione delle regole che prende un albero nuovo.
    static let currentVersion = 1

    /// I pezzi (giorni fatti) che fanno un tratto di ramo.
    static let unit = 6

    struct Point: Equatable {
        var x: Double
        var y: Double

        static func + (a: Point, b: Point) -> Point { Point(x: a.x + b.x, y: a.y + b.y) }
        static func - (a: Point, b: Point) -> Point { Point(x: a.x - b.x, y: a.y - b.y) }
        static func * (a: Point, k: Double) -> Point { Point(x: a.x * k, y: a.y * k) }
        var length: Double { (x * x + y * y).squareRoot() }
    }

    /// La direzione di un angolo in gradi da «su», positivi verso destra.
    static func direction(_ degrees: Double) -> Point {
        let r = radians(degrees)
        return Point(x: sin(r), y: -cos(r))
    }

    static func radians(_ degrees: Double) -> Double { degrees * (Double.pi / 180) }

    // MARK: - Il legno

    /// Un tratto di ramo, in coordinate della chioma: una curva decisa quando nasce. Mentre cresce
    /// se ne vede l'inizio (`part`), e la parte già cresciuta non cambia mai.
    struct Segment: Equatable {
        let from: Point
        let control: Point
        let to: Point
        /// 0 il fusto, 1 i rami grandi, 2 i rametti.
        let depth: Int
        /// Il tratto da cui parte: quello prima sullo stesso ramo, o quello dove il ramo si attacca.
        let parent: Int?

        func point(_ t: Double) -> Point {
            let u = 1 - t
            return Point(x: u * u * from.x + 2 * u * t * control.x + t * t * to.x,
                         y: u * u * from.y + 2 * u * t * control.y + t * t * to.y)
        }

        /// L'inizio della curva fino a `f` (de Casteljau): è la stessa curva, solo più corta.
        func part(_ f: Double) -> (from: Point, control: Point, to: Point) {
            (from, from + (control - from) * f, point(f))
        }
    }

    /// Il posto di una foglia: nasce col suo pezzo e non si sposta più.
    struct Slot: Equatable {
        /// Il tratto che lo porta.
        let segment: Int
        /// Dove il picciolo si attacca al ramo.
        let base: Point
        /// La direzione della foglia, in gradi da «su», e la sua lunghezza.
        let angle: Double
        let length: Double
        /// Da che parte del ramo sta: -1 o 1.
        let side: Double
        /// La foglia: due curve (`q` → `c1` `c2` → `tip` → `c3` `c4` → `q`), dal picciolo alla punta.
        let q: Point
        let c1: Point
        let c2: Point
        let tip: Point
        let c3: Point
        let c4: Point
        /// Il centro del bocciolo, fra il picciolo e il ramo.
        let bud: Point
        /// Fissa per ogni posto: decide l'ordine in cui i posti liberi si riempiono dopo uno
        /// slancio perso.
        let key: Double
        /// Fisso anche lui: quali foglie stanno sopra e quali sotto.
        let layer: Double

        /// La nervatura: dal picciolo verso la punta, per tre quarti.
        var vein: (Point, Point) { (q, q + (tip - q) * (0.66 / 0.86)) }
    }

    /// Una radice: una linea che si allunga col tempo, senza mai cambiare la strada già fatta.
    struct Root: Equatable {
        /// Fisso per ogni radice: domani la stessa radice ha lo stesso numero.
        let id: Int
        let points: [Point]
        /// 0 le radici grandi, 1 le radichette.
        let depth: Int
        /// Quanto è grossa all'attacco, rispetto al tronco (si moltiplica per `Tree.rootScale`).
        let width: Double
    }

    /// Il raggio del bocciolo.
    static let budRadius = 0.33

    /// Lo spessore (intero, non mezzo) di un tratto che porta `load` tratti di legno.
    static func thickness(_ load: Double) -> Double { 0.3 + 0.42 * load.squareRoot() }

    // MARK: - L'albero di una storia

    /// Un giorno della serie di adesso, dal più vecchio a oggi.
    enum SeriesDay: Equatable {
        /// Giorno fatto: una foglia, del colore di quel mattino.
        case done(MoodColor)
        /// Giorno libero o giornata piena: la serie passa, e lascia un bocciolo.
        case rest
    }

    struct Leaf: Equatable {
        let slot: Int
        let mood: MoodColor
    }

    struct Tree: Equatable {
        let version: Int
        /// I giorni fatti in tutto, cioè i pezzi di legno.
        let pieces: Int
        /// Quanto è alto il tronco sotto la chioma: cresce dal basso e la porta su.
        let trunkHeight: Double
        /// Quanto è grosso il tronco in cima (in basso si allarga).
        let trunkWidth: Double
        /// Per lo spessore delle radici: `Root.width` per questo, più `rootTip` in punta.
        let rootScale: Double
        let rootTip: Double
        let segments: [Segment]
        /// Quanto si vede di ogni tratto: da un sesto a tutto.
        let fractions: [Double]
        /// Quanto legno porta ogni tratto, se stesso compreso (in tratti): serve allo spessore.
        let load: [Double]
        let slots: [Slot]
        /// Le foglie della serie, dalla più vecchia: l'ultima è quella di oggi (o dell'ultimo
        /// giorno fatto).
        let leaves: [Leaf]
        /// I posti che hanno un bocciolo.
        let buds: [Int]
        /// In coordinate del terreno: `y` 0 è la superficie, la base del tronco è in (0, 0).
        let roots: [Root]

        /// Lo spessore del tratto `i`.
        func width(_ i: Int) -> Double { TreeGrowth.thickness(load[i]) }
    }

    /// L'albero di una storia: `pieces` giorni fatti in tutto, `series` la serie di adesso.
    static func tree(pieces: Int, series: [SeriesDay], version: Int = currentVersion) -> Tree {
        tree(wood: wood(pieces: max(pieces, 0), version: version), series: series, version: version)
    }

    /// L'albero da un legno già costruito (il banco ne costruisce di suoi).
    static func tree(wood: Wood, series: [SeriesDay], version: Int) -> Tree {
        let n = wood.slots.count
        let done = series.compactMap { day -> MoodColor? in
            if case .done(let mood) = day { return mood } else { return nil }
        }
        // Una serie più lunga dei giorni fatti non può esserci: si tengono gli ultimi.
        let moods = Array(done.suffix(n))
        let order = leafSlots(pieces: n, streak: moods.count, keys: wood.slots.map(\.key))
        let leaves = zip(order, moods).map { Leaf(slot: $0, mood: $1) }

        // I boccioli: un giorno di riposo dopo un giorno fatto, alla base della sua foglia. Vengono
        // dalla serie, quindi quando la serie riparte cadono con le foglie.
        var buds: [Int] = []
        var lastLeaf: Int?
        var doneSeen = 0
        let skipped = done.count - moods.count
        for day in series {
            switch day {
            case .done:
                doneSeen += 1
                lastLeaf = doneSeen > skipped ? order[doneSeen - skipped - 1] : nil
            case .rest:
                if let leaf = lastLeaf, buds.last != leaf { buds.append(leaf) }
            }
        }

        let units = wood.segments.count
        let fractions = wood.grown.map { Double($0) / Double(unit) }
        let load = load(of: wood.segments, fractions: fractions)
        let grow = min(2.2, 0.5 + 0.12 * Double(units))
        let trunkWidth = load.first.map { thickness($0) } ?? thickness(0)
        return Tree(version: version, pieces: n, trunkHeight: trunkHeight(units: units), trunkWidth: trunkWidth,
                    rootScale: trunkWidth * grow, rootTip: 0.06 * grow,
                    segments: wood.segments, fractions: fractions, load: load, slots: wood.slots,
                    leaves: leaves, buds: buds, roots: roots(units: units, version: version))
    }

    /// Dove stanno le foglie della serie: la foglia `k` (la prima è 0) prende, fra i posti che ci
    /// sono il giorno in cui nasce, quello libero con la chiave più bassa.
    ///
    /// Dipende solo da quanti giorni fatti in tutto e da quanto è lunga la serie, quindi non serve
    /// ricordarsi gli scudi né le serie di prima. Una serie che non si è mai rotta ha le foglie
    /// ognuna sul posto del suo pezzo (c'è un posto libero solo, il nuovo); dopo una rottura le
    /// foglie nuove si spargono su tutto l'albero. Domani le foglie di oggi restano dove sono.
    static func leafSlots(pieces: Int, streak: Int, keys: [Double]) -> [Int] {
        let s = min(max(streak, 0), pieces, keys.count)
        let before = min(pieces, keys.count) - s
        var taken = Set<Int>()
        var order: [Int] = []
        for k in 0..<s {
            var best = -1
            for j in 0..<(before + k + 1) where !taken.contains(j) {
                if best < 0 || keys[j] < keys[best] { best = j }
            }
            taken.insert(best)
            order.append(best)
        }
        return order
    }

    /// Il tronco sotto la chioma, con `units` tratti di legno: niente finché è un germoglio, poi si
    /// alza piano.
    static func trunkHeight(units: Int) -> Double {
        units <= 3 ? 0 : 26 * (1 - exp(-Double(units - 3) / 30))
    }

    /// Quanto legno porta ogni tratto: quanto se ne vede di lui e di tutti quelli che ne discendono.
    static func load(of segments: [Segment], fractions: [Double]) -> [Double] {
        var load = fractions
        for i in segments.indices.reversed() {
            if let parent = segments[i].parent { load[parent] += load[i] }
        }
        return load
    }

    // MARK: - Il legno, pezzo per pezzo

    struct Wood {
        /// I tratti, nell'ordine in cui hanno cominciato a crescere.
        var segments: [Segment] = []
        /// Quanti pezzi ha ogni tratto: da 1 a `unit`.
        var grown: [Int] = []
        /// Un posto per pezzo, nell'ordine dei giorni fatti.
        var slots: [Slot] = []

        /// Il legno di quando i pezzi erano `pieces`: l'inizio di questo, perché niente si sposta.
        func prefix(_ pieces: Int) -> Wood {
            let slots = Array(slots.prefix(max(pieces, 0)))
            let count = (slots.map(\.segment).max() ?? -1) + 1
            var grown = Array(repeating: 0, count: count)
            for slot in slots { grown[slot.segment] += 1 }
            return Wood(segments: Array(segments.prefix(count)), grown: grown, slots: slots)
        }
    }

    /// L'ultimo legno costruito: i pezzi di domani si aggiungono a quelli di oggi.
    private static var grower = Grower(version: currentVersion)

    /// Il legno dopo `pieces` giorni fatti.
    static func wood(pieces: Int, version: Int = currentVersion) -> Wood {
        if grower.version != version { grower = Grower(version: version) }
        // Meno pezzi di quelli già fatti: è l'inizio del legno che c'è.
        if grower.wood.slots.count >= pieces { return grower.wood.prefix(pieces) }
        while grower.wood.slots.count < pieces { grower.addPiece() }
        return grower.wood
    }

    /// Costruisce il legno un pezzo alla volta. Versione 1 (le regole sono in cima al file).
    struct Grower {
        let version: Int
        private(set) var wood = Wood()

        // MARK: Misure (versione 1)

        /// La lunghezza (in tratti) di ogni coppia di rami grandi, dal basso, dei rametti e del fusto.
        private static let pairLengths = [8, 7, 6, 5, 4, 3, 3]
        private static let twigLength = 3
        private static let leaderLength = 9
        /// Gradi per unità di spostamento: il fusto torna verso il centro.
        private static let centering = 2.5
        /// Quanto si allunga il tratto dalla parte più leggera, e al massimo.
        private static let evenGain = 1.5
        private static let evenCap = 0.15

        private enum Kind { case leader, primary, twig }

        private struct Branch {
            let kind: Kind
            /// Il ramo da cui spunta.
            let parent: Int?
            /// Il tratto (fra quelli decisi) dove si attacca.
            let attach: Int?
            let side: Double
            let start: Double
            var maxLength: Int
            var nodes: [Point]
            var angles: [Double]
            /// I suoi tratti, fra quelli decisi.
            var plans: [Int] = []

            var depth: Int {
                switch kind {
                case .leader: 0
                case .primary: 1
                case .twig: 2
                }
            }
        }

        /// Un tratto deciso: la curva intera, il ramo, e il suo numero nel legno quando comincia.
        private struct Plan {
            let segment: Segment
            let angle: Double
            let branch: Int
            let parentPlan: Int?
            var grown = 0
            var wood: Int?
        }

        private var branches: [Branch] = []
        /// Le coppie di rami grandi e di rametti: sinistra, destra.
        private var pairs: [(left: Int, right: Int)] = []
        private var twigs: [(left: Int, right: Int)] = []
        private var plans: [Plan] = []
        /// I pezzi che aspettano: il tratto e il numero del pezzo nel tratto.
        private var queue: [(Int, Int)] = []

        init(version: Int) {
            self.version = version
            var r = Noise(seed: Noise.mix(UInt64(version), 0, 0x50))
            branches.append(Branch(kind: .leader, parent: nil, attach: nil, side: 0, start: r.range(-3, 3),
                                   maxLength: Self.leaderLength, nodes: [Point(x: 0, y: 0)], angles: []))
        }

        /// Un giorno fatto: un pezzo in più. Dà sempre `true`: il legno ha sempre posto.
        @discardableResult
        mutating func addPiece() -> Bool {
            if queue.isEmpty {
                let chosen = nextBranches()
                if chosen.count == 1 {
                    let p = newPlan(chosen[0])
                    queue = (0..<unit).map { (p, $0) }
                } else {
                    // A coppia: il tratto dalla parte più leggera viene un po' più lungo, e comincia
                    // lui; poi un giorno per parte.
                    let wl = weight(-1), wr = weight(1)
                    let c = max(-Self.evenCap, min(Self.evenCap, Self.evenGain * (wr - wl) / max(wl + wr, 1e-9)))
                    let l = newPlan(chosen[0], factor: 1 + c)
                    let r = newPlan(chosen[1], factor: 1 - c)
                    let (first, other) = wl <= wr ? (l, r) : (r, l)
                    queue = (0..<unit).flatMap { [(first, $0), (other, $0)] }
                }
            }
            let (p, j) = queue.removeFirst()
            if plans[p].grown == 0 {
                plans[p].wood = wood.segments.count
                let s = plans[p].segment
                wood.segments.append(Segment(from: s.from, control: s.control, to: s.to, depth: s.depth,
                                             parent: plans[p].parentPlan.flatMap { plans[$0].wood }))
                wood.grown.append(0)
            }
            plans[p].grown += 1
            let w = plans[p].wood ?? wood.segments.count - 1
            wood.grown[w] += 1

            // Il posto della foglia, a distanza fissa dall'inizio del tratto: domani non si sposta.
            let n = wood.slots.count
            let plan = plans[p]
            let base = plan.segment.point((Double(j) + 0.5) / Double(unit))
            var r = Noise(seed: Noise.mix(UInt64(version), UInt64(n), 0x71))
            let side: Double = j % 2 == 1 ? 1 : -1
            let angle = plan.angle + side * (50 + r.range(-16, 16))
            var length = 7.4 * (0.86 + 0.28 * r.unit()) * pow(0.9, Double(branches[plan.branch].depth))
            // Le prime foglie della piantina sono piccole, come foglioline appena nate.
            length *= min(1.0, 0.5 + 0.07 * Double(n))
            var key = Noise(seed: Noise.mix(UInt64(version), UInt64(n), 0x72))
            var layer = Noise(seed: Noise.mix(UInt64(version), UInt64(n), 0x73))
            wood.slots.append(Self.slot(segment: w, base: base, angle: angle, length: length, side: side,
                                        key: key.unit(), layer: layer.unit()))
            return true
        }

        // MARK: Che cosa cresce adesso

        /// Il ramo, o la coppia di rami, che prende il tratto nuovo.
        private mutating func nextBranches() -> [Int] {
            let nl = branches[0].plans.count
            if nl < 3 { return [0] }
            while true {
                let leader = branches[0]
                // Il più indietro rispetto alla sua lunghezza; a parità, nell'ordine.
                var best: (ratio: Double, order: Int, pick: Pick)?
                func consider(_ ratio: Double, _ order: Int, _ pick: Pick) {
                    if best == nil || (ratio, order) < (best!.ratio, best!.order) { best = (ratio, order, pick) }
                }
                // Il fusto resta sempre un po' avanti, così la chioma ha una cima.
                if nl < leader.maxLength {
                    consider(Double(nl) / Double(leader.maxLength) - 0.12, 0, .grow([0]))
                }
                for (i, pair) in pairs.enumerated() {
                    let b = branches[pair.left]
                    if b.plans.count < b.maxLength {
                        consider(Double(b.plans.count) / Double(b.maxLength), 1 + i, .grow([pair.left, pair.right]))
                    }
                }
                for (i, pair) in twigs.enumerated() {
                    let b = branches[pair.left]
                    if b.plans.count < b.maxLength {
                        consider(Double(b.plans.count) / Double(b.maxLength) + 0.05, 20 + i, .grow([pair.left, pair.right]))
                    }
                }
                // Una coppia nuova, quando l'ultima ha almeno tre tratti e il fusto è alto
                // abbastanza: i rami in basso restano sempre un po' più lunghi di quelli in alto.
                let count = pairs.count
                if count < Self.pairLengths.count, nl >= count + 2,
                   count == 0 || branches[pairs[count - 1].left].plans.count >= 3 {
                    consider(0, 1 + count, .newPair(count))
                }
                // I rametti, a coppie anche loro: uno sul ramo di sinistra, uno sul suo compagno.
                for (i, pair) in pairs.enumerated() {
                    let on = twigs.filter { branches[$0.left].parent == pair.left }.count
                    if on < 2, branches[pair.left].plans.count >= 3 + 2 * on, twigs.count < 2 * i + 4 {
                        consider(0.3 + 0.2 * Double(on), 20 + twigs.count, .newTwigs(i, on))
                        break
                    }
                }
                guard let pick = best?.pick else {
                    // Tutti arrivati: tutte le lunghezze crescono di un tratto, la chioma si allarga.
                    for i in branches.indices { branches[i].maxLength += 1 }
                    continue
                }
                switch pick {
                case .grow(let chosen): return chosen
                case .newPair(let p): return bornPair(p)
                case .newTwigs(let i, let k): return bornTwigs(i, k)
                }
            }
        }

        private enum Pick {
            case grow([Int])
            case newPair(Int)
            case newTwigs(Int, Int)
        }

        /// La coppia `p` di rami grandi: uno in cima al tratto `p` del fusto, l'altro a metà del
        /// tratto dopo, dall'altra parte. Chi sta più in basso, a turno.
        private mutating func bornPair(_ p: Int) -> [Int] {
            var r = Noise(seed: Noise.mix(UInt64(version), UInt64(p), 0x61))
            let low: Double = p % 2 == 0 ? -1 : 1
            let size = Double(max(34, 66 - 6 * p))
            let leader = branches[0]
            var made: [Int] = []
            for (side, plan, t) in [(low, leader.plans[p], 1.0), (-low, leader.plans[p + 1], 0.5)] {
                let angle = side * (size + r.range(-4, 4))
                branches.append(Branch(kind: .primary, parent: 0, attach: plan, side: side, start: angle,
                                       maxLength: Self.pairLengths[p], nodes: [plans[plan].segment.point(t)],
                                       angles: []))
                made.append(branches.count - 1)
            }
            made.sort { branches[$0].side < branches[$1].side }
            pairs.append((made[0], made[1]))
            return made
        }

        /// Due rametti, uno per ramo della coppia `i`, al nodo `1 + 2k`.
        private mutating func bornTwigs(_ i: Int, _ k: Int) -> [Int] {
            var r = Noise(seed: Noise.mix(UInt64(version), UInt64(twigs.count), 0x62))
            let node = 1 + 2 * k
            var made: [Int] = []
            for x in [pairs[i].left, pairs[i].right] {
                let b = branches[x]
                let angle = b.angles[node - 1] + (k == 0 ? b.side * 30 : -b.side * 26) + r.range(-4, 4)
                branches.append(Branch(kind: .twig, parent: x, attach: b.plans[node - 1], side: b.side, start: angle,
                                       maxLength: Self.twigLength, nodes: [b.nodes[node]], angles: []))
                made.append(branches.count - 1)
            }
            twigs.append((made[0], made[1]))
            return made
        }

        /// Il tratto nuovo del ramo `b`; `factor` lo allunga o lo accorcia un po'.
        private mutating func newPlan(_ b: Int, factor: Double = 1) -> Int {
            var r = Noise(seed: Noise.mix(UInt64(version), UInt64(plans.count), 0x51))
            let branch = branches[b]
            let leader = branch.kind == .leader
            let p0 = branch.nodes[branch.nodes.count - 1]
            let a: Double
            if let last = branch.angles.last {
                // Il fusto torna piano verso il centro: se pende, si porta dietro tutta la chioma.
                a = last * (leader ? 0.8 : 0.93) + r.range(-4, 4) - (leader ? Self.centering * p0.x : 0)
            } else {
                a = branch.start
            }
            let si = Double(branch.plans.count)
            var length: Double
            switch branch.kind {
            case .leader: length = 10.5 * pow(0.95, si)
            case .primary: length = 9 * pow(0.93, si)
            case .twig: length = 6 * pow(0.88, si)
            }
            length *= r.range(0.94, 1.06) * factor
            let ar = radians(a)
            let p1 = Point(x: p0.x + length * sin(ar), y: p0.y - length * cos(ar))
            // I rami si piegano un po' verso l'alto, mai verso il basso.
            let bend = (leader ? r.range(-0.06, 0.06) : -r.range(0.03, 0.1) * (a > 0 ? 1 : -1)) * length
            let mx = (p0.x + p1.x) / 2, my = (p0.y + p1.y) / 2
            let control = Point(x: mx + cos(ar) * bend, y: my + sin(ar) * bend)
            plans.append(Plan(segment: Segment(from: p0, control: control, to: p1, depth: branch.depth, parent: nil),
                              angle: a, branch: b, parentPlan: branch.plans.last ?? branch.attach))
            branches[b].plans.append(plans.count - 1)
            branches[b].nodes.append(p1)
            branches[b].angles.append(a)
            return plans.count - 1
        }

        /// Quanto legno c'è da una parte (lunghezza per distanza dal centro).
        private func weight(_ side: Double) -> Double {
            var w = 0.0
            for (i, s) in wood.segments.enumerated() {
                let f = Double(wood.grown[i]) / Double(unit)
                let x = s.point(f / 2).x
                if x * side > 0 { w += abs(x) * f }
            }
            return w
        }

        /// Il posto di una foglia: la sua forma, con la punta che pende un po'.
        static func slot(segment: Int, base: Point, angle: Double, length l: Double, side: Double,
                                 key: Double, layer: Double) -> Slot {
            let ar = radians(angle)
            var d = Point(x: sin(ar), y: -cos(ar) + 0.34)
            d = d * (1 / max(d.length, 1e-9))
            let p = Point(x: -d.y, y: d.x)
            let q = base + d * (l * 0.14)
            let tip = base + d * l
            let hw = 0.33 * l
            return Slot(segment: segment, base: base, angle: angle, length: l, side: side,
                        q: q,
                        c1: q + p * (hw * 1.15) + d * (l * 0.12),
                        c2: tip - d * (l * 0.32) + p * (hw * 0.78),
                        tip: tip,
                        c3: tip - d * (l * 0.32) - p * (hw * 0.7),
                        c4: q - p * (hw * 1.08) + d * (l * 0.12),
                        bud: base + direction(angle - side * 26) * (budRadius * 1.4),
                        key: key, layer: layer)
        }
    }

    // MARK: - Le radici

    /// Le radici con `units` tratti di legno. Ogni radice ha una strada fissa, decisa dal suo
    /// numero: col tempo se ne vede un pezzo più lungo, e le radichette spuntano quando la radice
    /// arriva al loro punto. Nessuna strada già fatta cambia.
    static func roots(units: Int, version: Int = currentVersion) -> [Root] {
        // Le radici grandi: due subito, poi una nuova coppia di tanto in tanto, l'ultima dritta giù.
        let births = [0, 0, 3, 3, 9, 9, 18, 18, 30]
        let steeps: [Double] = [14, 14, 40, 40, 62, 62, 26, 26, 84]
        var result: [Root] = []
        for (i, birth) in births.enumerated() where units >= birth {
            let last = i == births.count - 1
            let side: Double = last ? 1 : (i % 2 == 0 ? -1 : 1)
            var r = Noise(seed: Noise.mix(UInt64(version), UInt64(i), 0x200))
            let visible = min(60, Int(3 + 2.6 * Double((units - birth) * 2).squareRoot()))
            var points = [Point(x: last ? 0 : side * 0.54, y: 0.8)]
            var angles = [steeps[i]]
            var a = steeps[i]
            for _ in 0..<60 {
                a = min(88, a + 1.6 + r.range(-1.5, 1.5))
                let p = points[points.count - 1]
                points.append(Point(x: p.x + side * cos(radians(a)) * 0.9, y: p.y + sin(radians(a)) * 0.9))
                angles.append(a)
            }
            let width = last ? 0.38 : 0.52 - 0.05 * Double(i / 2)
            result.append(Root(id: i * 1000, points: Array(points.prefix(visible + 1)), depth: 0, width: width))

            // Le radichette, a punti fissi della radice.
            for (k, at) in [7, 13, 20, 28, 37, 47].enumerated() where visible > at + 2 {
                var s = Noise(seed: Noise.mix(UInt64(version), UInt64(i), UInt64(k) &+ 0x300))
                if s.unit() > 0.78 { continue }
                let sign: Double = s.unit() < 0.5 ? -1 : 1
                var a2 = max(4, min(88, angles[at] + sign * s.range(22, 40)))
                var sub = [points[at]]
                for _ in 0..<30 {
                    a2 = min(88, a2 + 1.6 + s.range(-1.5, 1.5))
                    let p = sub[sub.count - 1]
                    sub.append(Point(x: p.x + side * cos(radians(a2)) * 0.65, y: p.y + sin(radians(a2)) * 0.65))
                }
                let subVisible = min(30, (visible - at) / 2 + 1)
                result.append(Root(id: i * 1000 + (k + 1) * 10, points: Array(sub.prefix(subVisible + 1)), depth: 1,
                                   width: width * (1 - Double(at) / 60) * 0.55))
            }
        }
        return result
    }

    // MARK: - Numeri ripetibili

    /// SplitMix64: stessi numeri a parità di seme. Sta qui e non si condivide con lo sfondo: se
    /// cambiasse quello, gli alberi non devono cambiare. `gen11.py` ha la stessa copia.
    struct Noise {
        private var state: UInt64
        init(seed: UInt64) { state = seed }

        static func mix(_ a: UInt64, _ b: UInt64, _ c: UInt64) -> UInt64 {
            var h: UInt64 = 0xCBF29CE484222325
            for v in [a, b, c] {
                h = (h ^ v) &* 0x100000001B3
                h ^= h >> 29
            }
            return h
        }

        mutating func unit() -> Double {
            state = state &+ 0x9E3779B97F4A7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
            z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
            z = z ^ (z >> 31)
            return Double(z >> 11) / Double(UInt64(1) << 53)
        }

        mutating func range(_ a: Double, _ b: Double) -> Double { a + unit() * (b - a) }
    }
}
