import SwiftUI

extension Color {
    /// Colore che cambia tra Light e Dark Mode, come da design system (sezione "Colori").
    init(light: String, dark: String) {
        self.init(UIColor { trait in
            UIColor(Color(hex: trait.userInterfaceStyle == .dark ? dark : light))
        })
    }

    init(hex: String) {
        let c = HexColor.channels(hex)
        self.init(.sRGB, red: c.red, green: c.green, blue: c.blue, opacity: 1)
    }
}

/// Un colore scritto in esadecimale («RRGGBB»), nei suoi tre canali da 0 a 1. Un posto solo per
/// leggerlo: `Color(hex:)`, `UIColor(hex:alpha:)` e le sfumature dell'albero (`TreeTint`).
enum HexColor {
    nonisolated static func channels(_ hex: String) -> (red: Double, green: Double, blue: Double) {
        let digits = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var rgb: UInt64 = 0
        Scanner(string: digits).scanHexInt64(&rgb)
        return (Double((rgb >> 16) & 0xFF) / 255, Double((rgb >> 8) & 0xFF) / 255, Double(rgb & 0xFF) / 255)
    }
}

/// Design system — sezione "Colori" del design handoff, rifatta il 13 ottobre 2026.
///
/// **Tutti i colori dell'app stanno qui e in `MoodPalette`**: nessuna schermata ne scrive uno a
/// mano. Fondi, carte e testi vengono dalla tavola #8 («La tua tavolozza», scelta da Daniele):
/// nel chiaro quelli della proposta Autunno; **al buio un nero quasi neutro** (issue #28), al
/// posto del blu notte di settembre, così sul fondo si distingue solo il colore della giornata.
enum AppColors {
    static let background = Color(light: Light.background, dark: Dark.background)
    /// Il fondo delle schermate col colore della giornata (Home, festa, onboarding).
    static let backgroundAlt = Color(light: Light.backgroundAlt, dark: Dark.background)
    static let ink = Color(light: Light.ink, dark: Dark.ink)
    static let inkOnDark = Color(hex: Light.inkOnDark)
    static let primaryButtonBackground = Color(light: Light.ink, dark: Dark.ink)
    static let primaryButtonText = Color(light: Light.inkOnDark, dark: Dark.background)
    static let cardBackground = Color(light: Light.card, dark: Dark.card)
    /// Il fondo bianco di Parliamone: niente macchie e niente colore (issue #30).
    static let plainBackground = Color(light: "FFFFFF", dark: Dark.background)
    /// Pausa, giornata piena, giorno libero: il segno di un giorno che non rompe niente.
    static let rest = Color(light: Light.rest, dark: Dark.rest)
    /// La crema calda al centro delle cose che nascono (il nucleo dell'Orbita, la gemma).
    static let cream = Color(light: Light.cream, dark: Dark.cream)
    /// Il legno dell'albero (#8): tronco, rami, radici.
    static let wood = Color(light: Light.wood, dark: Dark.wood)
    /// La terra in sezione sotto l'albero: il colore e la linea della superficie.
    static let soil = Color(light: "E3DBC9", dark: "2A2C29")
    static let soilLine = Color(light: "C9BEA6", dark: "4A4A43")

    enum Light {
        static let background = "F7F6F1"
        static let backgroundAlt = "FAF9F5"
        static let card = "F2F1EA"
        static let ink = "22231F"
        static let inkOnDark = "FCFBF8"
        static let rest = "ADA999"
        static let cream = "FFF8EA"
        static let wood = "8A8070"
        /// L'ombra dentro la chioma: le foglie più interne e più basse tirano a questo bruno (al
        /// buio, verso il fondo).
        static let leafShadow = "5B4F3E"
    }

    enum Dark {
        /// Nero vero (7 novembre 2026, scelto da Daniele: «davvero nero e non grigino»). Il
        /// colore dell'umore al buio è luce che si accende sul nero, non un velo steso sopra.
        static let background = "000000"
        static let card = "161A1B"
        /// Una carta che si alza dal fondo (il cerchio del respiro in Parliamone).
        static let raisedCard = "1E2324"
        static let ink = "EDEFEB"
        static let rest = "666B66"
        static let cream = "FFF5E3"
        static let wood = "8E877D"
    }

    /// Testo secondario: opacità dell'inchiostro, non un colore dedicato (design system).
    /// Sul fondo scuro l'opacità è più alta di 0.14 rispetto al chiaro: il testo tenue sparisce
    /// prima. Nel chiaro è esattamente `ink.opacity(lightAlpha)`.
    static func secondaryText(_ lightAlpha: Double) -> Color {
        Color(UIColor { trait in
            trait.userInterfaceStyle == .dark
                ? UIColor(hex: Dark.ink, alpha: min(lightAlpha + 0.14, 0.96))
                : UIColor(hex: Light.ink, alpha: lightAlpha)
        })
    }

    /// Testo piccolo (sotto i 18 punti): nel chiaro mai meno di 4,5 a 1 sulla carta (passo 8 del
    /// piano, novembre 2026; prima arrivava a 0,42, circa 2,7 a 1). Al buio resta come
    /// `secondaryText`, che i minimi li passa già.
    /// `onColor`: sulla Home, dove sotto può esserci il colore pieno dell'umore, ne serve di più.
    static func smallText(_ lightAlpha: Double, onColor: Bool = false) -> Color {
        readable(lightAlpha, floor: onColor ? 0.74 : 0.66)
    }

    /// Testo grande e icone (da 18 punti in su): nel chiaro mai meno di 3 a 1.
    static func softText(_ lightAlpha: Double) -> Color { readable(lightAlpha, floor: 0.5) }

    private static func readable(_ lightAlpha: Double, floor: Double) -> Color {
        Color(UIColor { trait in
            trait.userInterfaceStyle == .dark
                ? UIColor(hex: Dark.ink, alpha: min(lightAlpha + 0.14, 0.96))
                : UIColor(hex: Light.ink, alpha: max(lightAlpha, floor))
        })
    }

    /// Carta appena accennata, piatta, senza macchie sotto (Parliamone, 7a–7c): nel chiaro
    /// l'inchiostro al 4,5% del design, al buio la carta (non un bianco velato).
    static let quietCard = Color(UIColor { trait in
        trait.userInterfaceStyle == .dark
            ? UIColor(hex: Dark.card, alpha: 1)
            : UIColor(hex: Light.ink, alpha: 0.045)
    })

    /// Carte, pillole e tasti tondi appoggiati sopra le macchie. Nel chiaro sono bianco velato
    /// (`lightOpacity`, come nel design). Al buio il bianco velato sul nero è **grigio**: lì sono
    /// la carta, appena trasparente, così una macchia sotto si intuisce ancora.
    static func surface(_ lightOpacity: Double) -> Color {
        Color(UIColor { trait in
            trait.userInterfaceStyle == .dark
                ? UIColor(hex: Dark.card, alpha: 0.82)
                : UIColor(white: 1, alpha: lightOpacity)
        })
    }

    /// Il velo delle carte di **vetro** (pillola dei giorni, «Parliamone», la matita della Home):
    /// va sopra un `.ultraThinMaterial`. Nel chiaro è come `surface`. Al buio è leggero, così la
    /// luce dell'umore passa attraverso il vetro (7 novembre 2026, scelto da Daniele).
    static func glassTint(_ lightOpacity: Double) -> Color {
        Color(UIColor { trait in
            trait.userInterfaceStyle == .dark
                ? UIColor(hex: Dark.card, alpha: 0.38)
                : UIColor(white: 1, alpha: lightOpacity)
        })
    }

    /// Il filo sul bordo del vetro: al buio separa la carta dal nero; nel chiaro non c'è.
    static let glassEdge = Color(UIColor { trait in
        trait.userInterfaceStyle == .dark
            ? UIColor(white: 1, alpha: 0.10)
            : UIColor(white: 1, alpha: 0)
    })
}

extension UIColor {
    convenience init(hex: String, alpha: Double) {
        let c = HexColor.channels(hex)
        self.init(red: c.red, green: c.green, blue: c.blue, alpha: alpha)
    }
}

/// I colori d'umore (design system «Colori dell'umore»). Stesso significato ovunque nell'app:
/// macchie di sfondo, cursore, calendario, festa, puntini. Nessuna schermata ne scrive uno a mano.
///
/// Rifatti il 13 ottobre 2026 sulla tavola #8, scelti da Daniele a pop-up: bene è **miele** e
/// pesante **ardesia** (dalla proposta Autunno), né su né giù **vetro di mare** (dalla proposta
/// Estate). Il lilla e il beige di prima, a vederli tutti i giorni, stancavano.
/// «Pieno» non si sceglie più (1 ottobre) ma resta nei giorni passati: è un **corallo di
/// terra**, al posto del pesca.
enum MoodPalette {
    /// I colori di un umore in un tema.
    struct Family {
        /// Il tono più pieno: punti piccoli, che sul fondo devono vedersi.
        let dot: String
        /// Tre toni, dal più tipico al più chiaro: aloni, cerchi del calendario, la festa.
        let tones: [String]
        /// Le tinte delle macchie di sfondo, dalla più tipica alla più lontana. Lo stesso numero
        /// nei due temi, così la composizione del giorno non cambia passando al buio.
        let blobs: [String]
    }

    static func family(_ mood: MoodColor, dark: Bool) -> Family {
        if mood == .pieno { return coral(dark: dark) }
        return switch (mood, dark) {
        case (.leggero, false):
            Family(dot: "DFA544", tones: ["EDC373", "E8B65C", "F3D89F"],
                   blobs: ["F3D79A", "F7E4BC", "EFCD86", "F5DDA8"])
        case (.leggero, true):
            Family(dot: "F0BA58", tones: ["F5C86F", "E8AC48", "F8D896"],
                   // Oro luminoso (7 novembre 2026): al buio il miele è una luce calda.
                   blobs: ["F6C55C", "F9D27E", "F0B64C", "F7CB6A"])
        case (.nonSaprei, false):
            Family(dot: "72AFA4", tones: ["94C3B9", "83B9AE", "BEDCD5"],
                   blobs: ["C1E2DA", "D2EAE4", "B0D8CE", "C9E6DF"])
        case (.nonSaprei, true):
            Family(dot: "92D2C6", tones: ["A3D5CB", "7DBFB3", "C2E4DD"],
                   blobs: ["92D2C6", "A8DCD2", "80C6B9", "9DD7CC"])
        case (.pesante, false):
            Family(dot: "56709A", tones: ["7E92AE", "6C82A2", "A9B8CB"],
                   blobs: ["BACAE0", "CCD7E8", "A8BBD6", "9EB2D0", "C3D0E4"])
        default:
            Family(dot: "8EA9D3", tones: ["93ABCC", "6D88B0", "B3C4DB"],
                   blobs: ["8EA9D3", "A2B9DC", "7C98C6", "97B0D8", "7590C0"])
        }
    }

    /// Il corallo di terra di «pieno»: una terracotta accesa, che tira al rosso. Scelto da
    /// Daniele il 13 ottobre 2026 fra sei prove; le terracotte smorzate erano troppo spente.
    private static func coral(dark: Bool) -> Family {
        dark
            ? Family(dot: "F27A5E", tones: ["F68E74", "E8674A", "F9B19F"],
                     blobs: ["F27A5E", "F68E74", "E8674A", "F48468", "DE5E42"])
            : Family(dot: "D45F45", tones: ["E58068", "DC7056", "F2AE9C"],
                     blobs: ["F5BFB1", "F9D3C9", "F2AE9C", "EEA190", "F7C9BD"])
    }

    /// Il colore di un umore per aloni e cerchi (calendario, scheda del giorno, velatura della sera).
    static func color(for mood: MoodColor, dark: Bool) -> Color {
        Color(hex: family(mood, dark: dark).tones[0])
    }

    /// Il punto pieno di un umore, che cambia da solo col tema (puntini dell'attesa, Orbita).
    static func dot(_ mood: MoodColor) -> Color {
        Color(light: family(mood, dark: false).dot, dark: family(mood, dark: true).dot)
    }

    /// Dalla trasparenza che una macchia ha nel chiaro a quella che ha al buio. Segue l'umore:
    /// è da qui che leggero, pesante e pieno si distinguono. Il giallo va **acceso più degli
    /// altri**, al contrario del chiaro, dove il giallo su bianco pesa già tanto ed è il più tenue.
    ///
    /// 7 novembre 2026, lo scuro definitivo: al buio una macchia è una **luce** (`BlobView`), piena
    /// al centro e spenta ai bordi, sul nero vero. Prima era una tinta stesa a un terzo di forza su
    /// tutto lo schermo, e un giallo poco luminoso diventava marrone, un blu nebbia. Ora la
    /// trasparenza è il centro della luce, ed è alta: il colore si vede per quello che è.
    static func darkOpacity(fromLight light: Double, mood: MoodColor) -> Double {
        switch mood {
        case .leggero: min(light * 2.0, 0.95)
        case .pieno: min(light * 1.7, 0.9)
        case .pesante, .nonSaprei: min(light * 1.6, 0.85)
        }
    }

    /// Una macchia disegnata a mano per il chiaro, portata al buio: stessa posizione e misura,
    /// tinta della famiglia scura (la `index`-esima), trasparenza con la regola qui sopra.
    /// `strength` riporta le opacità scritte a mano (spesso .7–.95) a quelle del generatore.
    static func darkened(_ blob: MoodBlob, mood: MoodColor, index: Int, strength: Double = 0.65) -> MoodBlob {
        let tones = family(mood, dark: true).blobs
        return MoodBlob(h: blob.h, v: blob.v, width: blob.width, height: blob.height,
                        color: Color(hex: tones[index % tones.count]), blur: blob.blur,
                        opacity: darkOpacity(fromLight: blob.opacity * strength, mood: mood),
                        drift: blob.drift, duration: blob.duration)
    }
}

/// Font "Outfit" (design system). I file del font locale non sono ancora stati forniti
/// (nel prototipo arrivava da Google Fonts) — finché non li aggiungiamo, iOS ripiega su
/// **Helvetica** (non sul carattere di sistema: misurato il 7 novembre 2026), e senza il peso
/// medio, che Helvetica non ha. `TextFitter` misura con lo stesso ripiego. `relativeTo` abilita
/// il supporto Dynamic Type.
extension Font {
    static func app(_ size: CGFloat, weight: Font.Weight = .regular, relativeTo style: Font.TextStyle = .body) -> Font {
        .custom("Outfit", size: size, relativeTo: style).weight(weight)
    }
}

/// Quanto può crescere il testo con l'impostazione dell'iPhone.
///
/// Tutta l'app segue il corpo scelto nelle impostazioni di sistema, e fino al più grande dei
/// corpi **normali** le schermate reggono: il testo va a capo e non si taglia niente. Oltre —
/// nella fascia «Testo più grande» dell'accessibilità — i titoli di questo design arrivano a
/// riempire lo schermo da soli, e senza un tetto le schermate si accavallano.
///
/// Il tetto è il primo gradino dell'accessibilità: il testo resta quasi il doppio di quello
/// normale, e tutto continua a stare al suo posto. Alzarlo vuol dire rifare le schermate perché
/// scorrano, non è una riga da cambiare.
extension View {
    func appTextScale() -> some View {
        dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }
}

enum AppSpacing {
    static let screenHorizontal: CGFloat = 28
    static let cardRadius: CGFloat = 20
    static let smallCardRadius: CGFloat = 16
}
