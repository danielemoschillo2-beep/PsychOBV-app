import SwiftUI

/// Sfondo delle schermate che rispondono al mattino: 3c, 3d, 10c, 10d.
///
/// Prima di settembre 2026 avevano colori fissi scritti a mano (3c era sempre gialla), così
/// il colore scelto sul cursore spariva proprio nel momento in cui l'app rispondeva.
/// Adesso prosegue: stessa tinta, composizione generata come sulla Home.
///
/// Il seme è il giorno, quindi **tutte le schermate della stessa mattina hanno lo stesso
/// sfondo**: passare da 10c a 3c non fa cambiare lo schermo sotto i piedi.
struct CheckInBackground: View {
    /// L'umore scelto sul cursore. `nil` se è stato saltato → beige «non saprei».
    let mood: MoodColor?
    var valence: Double? = nil
    let dark: Bool
    var screen: BlobComposer.Screen = .transition
    /// Per avere una composizione diversa a parità di giorno e umore (la sera usa «sera»).
    var variant: String = ""

    var body: some View {
        ZStack {
            MoodBlobBackground(
                relative: BlobComposer.compose(
                    mood: mood ?? .nonSaprei,
                    valence: valence,
                    screen: screen,
                    dark: dark,
                    variant: variant
                ),
                blendMode: dark ? .screen : .multiply
            )
            // Il colore sta anche dietro le scritte: sopra, il velo che le tiene leggibili.
            TextScrim(screen: screen, mood: mood ?? .nonSaprei, dark: dark)
        }
    }
}

/// `washIn` del design: il colore entra da trasparente e sfocato (40px) a pieno e nitido,
/// 1.1s `cubic-bezier(.16,.84,.28,1)`. Si usa quando una scelta riempie lo sfondo (4b).
struct WashIn: ViewModifier {
    let progress: Double

    func body(content: Content) -> some View {
        content
            .opacity(progress)
            .blur(radius: (1 - progress) * 40)
    }
}

extension AnyTransition {
    static var washIn: AnyTransition {
        .asymmetric(
            insertion: .modifier(active: WashIn(progress: 0), identity: WashIn(progress: 1)),
            removal: .opacity
        )
    }
}

extension Animation {
    static let washIn = Animation.timingCurve(0.16, 0.84, 0.28, 1, duration: 1.1)
}

/// Un pensiero del momento che spunta nella Home: come `washIn` (da trasparente e sfocato a
/// pieno), ma parte anche più piccolo e **si prende il suo tempo**, così tornando nella Home si
/// vede proprio il colore nuovo che nasce (settembre 2026).
///
/// Non tocca il livello intero: passa l'avanzamento alle macchie (`\.sprout`), e ognuna cresce,
/// si mette a fuoco e si accende per conto suo (`BlobView`). Un'opacità o una sfocatura sul
/// livello lo facevano disegnare a parte; a fine animazione il telefono toglieva quel passaggio,
/// le macchie tornavano di colpo a fondersi una per una col mattino, e dove si sovrapponevano il
/// colore cambiava in un fotogramma: sembrava uno scatto di posizione (issue #35).
struct Sprout: ViewModifier, Animatable {
    var progress: Double

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    func body(content: Content) -> some View {
        content.environment(\.sprout, progress)
    }
}

/// Quando un pensiero nuovo prende il posto di quello di prima: il vecchio sfuma, anche lui
/// macchia per macchia, per la stessa ragione.
struct SproutFade: ViewModifier, Animatable {
    var opacity: Double

    var animatableData: Double {
        get { opacity }
        set { opacity = newValue }
    }

    func body(content: Content) -> some View {
        content.environment(\.sproutFade, opacity)
    }
}

private nonisolated struct SproutKey: EnvironmentKey {
    static let defaultValue: Double = 1
}

private nonisolated struct SproutFadeKey: EnvironmentKey {
    static let defaultValue: Double = 1
}

extension EnvironmentValues {
    /// Il pensiero del momento che spunta: 0 appena nato (piccolo, sfocato, trasparente), 1 al
    /// suo posto. Tutte le altre macchie dell'app stanno a 1.
    var sprout: Double {
        get { self[SproutKey.self] }
        set { self[SproutKey.self] = newValue }
    }

    /// Il pensiero di prima che se ne va: 1 visibile, 0 sparito.
    var sproutFade: Double {
        get { self[SproutFadeKey.self] }
        set { self[SproutFadeKey.self] = newValue }
    }
}

extension AnyTransition {
    static var momentSprout: AnyTransition {
        .asymmetric(
            insertion: .modifier(active: Sprout(progress: 0), identity: Sprout(progress: 1)),
            removal: .modifier(active: SproutFade(opacity: 0), identity: SproutFade(opacity: 1))
        )
    }
}

extension Animation {
    /// Lenta all'inizio e lunga in coda: il colore compare piano e si assesta.
    static let momentSprout = Animation.timingCurve(0.3, 0.1, 0.25, 1, duration: 3.2)
}
