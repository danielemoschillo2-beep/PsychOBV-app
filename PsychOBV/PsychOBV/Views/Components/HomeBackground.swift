import SwiftUI

/// Sfondo della Home. Il colore arriva da **due momenti diversi** (design system, sezione 1):
/// il racconto del mattino tinge la parte alta, l'umore della sera prima resta come velatura
/// in basso. La giornata si legge dall'alto verso il basso.
///
/// Da settembre 2026 le posizioni non sono più scritte a mano: le genera `BlobComposer`,
/// una volta al giorno. Il carattere delle composizioni del design resta (1a poche e ariose
/// in alto, 1b raccolte e più in basso, 1c dense e ravvicinate): cambia solo il fatto che
/// due giorni non si somigliano.
///
/// Prima del check-in del mattino la Home **non ha colore in alto**: c'è solo l'alone della
/// sera prima, che è roba passata e si vede che è passata.
///
/// **Dopo il check-in della sera** (4 novembre 2026, prima prova di Daniele sul telefono) la Home
/// prende il colore di stasera, su tutto lo schermo come faceva il mattino, fino alle 4: la
/// giornata ormai si legge dalla sera, come nel calendario. Il mattino e la velatura di ieri non
/// si vedono più. Non serve un passaggio: si arriva dalla sera, che ha già quel colore.
struct HomeBackground: View {
    let morningMood: MoodColor?
    /// Posizione del cursore dell'umore (0…1), `nil` se saltato. Non sposta niente:
    /// agli estremi alza appena l'intensità del colore.
    var morningValence: Double? = nil
    /// Solo la **sera di ieri**: un colore più vecchio non resta appiccicato allo schermo.
    let previousEveningMood: MoodColor?
    /// L'umore di stasera, dopo il check-in della sera: prende il posto del mattino.
    var tonightMood: MoodColor? = nil
    var tonightValence: Double? = nil
    /// L'ultimo pensiero del momento di oggi: **si somma** alle macchie del mattino, con due
    /// macchie sue, senza sostituirle (issue #14).
    var moment: MomentTint? = nil
    let dark: Bool
    /// 0…1 mentre si tiene premuto «Fatto»: le macchie si allargano fino a riempire lo schermo.
    var bloom: CGFloat = 0

    var body: some View {
        ZStack {
            MoodBlobBackground(
                relative: composition,
                blendMode: dark ? .screen : .multiply,
                bloom: bloom
            )

            // Un livello a parte, così un pensiero nuovo spunta da solo senza far ridisegnare
            // le macchie del mattino. L'animazione la decide chi salva il pensiero (vedi
            // `HomeView`): riaprendo l'app il pensiero di prima c'è già, non rispunta. Come
            // spunta lo decide ogni macchia per conto suo (`Sprout`, issue #35).
            if let moment {
                MoodBlobBackground(
                    relative: momentBlobs(moment),
                    blendMode: dark ? .screen : .multiply,
                    bloom: bloom
                )
                .id(moment.id)
                .transition(.momentSprout)
            }

            // Il colore sta anche dietro le scritte: sopra, il velo che le tiene leggibili.
            if tonightMood ?? morningMood ?? previousEveningMood ?? moment?.mood != nil {
                TextScrim(screen: .home, mood: tonightMood ?? morningMood ?? moment?.mood, dark: dark, bloom: bloom)
            }
        }
    }

    /// Due macchie del carattere del pensiero, un po' più piccole di quelle del mattino: è un
    /// momento della giornata, non la giornata.
    ///
    /// Cercano i **vuoti** lasciati dal mattino (o dalla sera), ovunque siano (il generatore le
    /// mette dove le macchie della giornata sono più lontane), e dove comunque ne incrociano una
    /// si attenuano.
    /// Provate prima (settembre 2026): nella stessa zona pesca sul giallo diventava arancio;
    /// tutte sotto, o tutte di lato, facevano fasce.
    private func momentBlobs(_ moment: MomentTint) -> [RelativeBlob] {
        let day = dayBlobs

        return BlobComposer.compose(mood: moment.mood, valence: moment.valence, screen: .home,
                                    dark: dark, variant: "pensiero-\(moment.id)",
                                    around: day, limit: 2)
            .map { blob in
                var blob = blob
                // Dentro lo schermo: i vuoti più grandi stanno spesso ai bordi, e lì il pensiero
                // finiva dietro la barra in alto o fuori dal lato, e non lo si vedeva spuntare.
                // Al buio no: le luci stanno già dentro lo schermo, e spinte verso il centro
                // finirebbero sotto la frase (7 novembre 2026).
                if !dark {
                    blob.x = min(max(blob.x, 0.15), 0.85)
                    blob.y = min(max(blob.y, 0.2), 0.82)
                }
                blob.width *= 0.9
                blob.height *= 0.9
                // Due colori pieni uno sull'altro fanno fango: vicino al mattino si attenua,
                // ma poco, sennò il pensiero sparisce.
                if let nearest = day.map({ hypot($0.x - blob.x, ($0.y - blob.y) * 0.62) }).min(),
                   nearest < 0.2 {
                    blob.opacity *= Double(0.8 + 0.2 * nearest / 0.2)
                }
                return blob
            }
    }

    /// Le macchie della giornata: quelle di stasera se la sera c'è già stata, se no quelle del
    /// mattino. Stasera ha una composizione sua (`variant`), anche se l'umore è lo stesso.
    private var dayBlobs: [RelativeBlob] {
        if let tonightMood {
            return BlobComposer.compose(mood: tonightMood, valence: tonightValence, screen: .home,
                                        dark: dark, variant: "sera")
        }
        return morningMood.map {
            BlobComposer.compose(mood: $0, valence: morningValence, screen: .home, dark: dark)
        } ?? []
    }

    /// La velatura della sera sta **sotto** le macchie del mattino: la giornata di oggi
    /// copre quella di ieri, non il contrario. Dopo la sera di oggi la velatura di ieri non c'è più.
    private var composition: [RelativeBlob] {
        let day = dayBlobs
        guard tonightMood == nil, let evening = previousEveningMood else { return day }
        return [BlobComposer.eveningVeil(mood: evening, over: day, dark: dark)] + day
    }
}
