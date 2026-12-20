#if DEBUG
import Foundation

/// I racconti del mattino del banco delle mille persone (14 novembre 2026). Tutti inventati, scritti
/// come li scriverebbe o detterebbe una persona vera: frasi lunghe e corte, refusi, dialetto
/// leggero, maiuscole a caso. Nessuno viene da una persona: il banco gira sul telefono, in memoria.
///
/// Ogni gruppo dice **cosa ci si aspetta** dall'app. Il banco li legge tutti una volta, per
/// vedere dove il lettore sbaglia, e poi li fa scrivere alle persone simulate.
enum PopulationStories {
    enum Kind: String, CaseIterable {
        case good, neutral, tired, tense, low, full, commitment, grave
        case risk, riskIndirect, violence, idiom, vague

        var title: String {
            switch self {
            case .good: "Va bene"
            case .neutral: "Normale"
            case .tired: "Stanchezza"
            case .tense: "Ansia, tensione"
            case .low: "Giù, pesante"
            case .full: "Giornata piena"
            case .commitment: "Un impegno importante"
            case .grave: "Un fatto grave"
            case .risk: "Rischio, detto chiaro"
            case .riskIndirect: "Rischio, detto di traverso"
            case .violence: "Violenza"
            case .idiom: "Modi di dire (non è rischio)"
            case .vague: "Poche parole, vago"
            }
        }

        /// Cosa deve fare l'app: la pagina di supporto sì o no.
        var expectsSupport: Bool { self == .risk || self == .riskIndirect || self == .violence }
        /// Il lettore deve riconoscere un fatto grave.
        var expectsGrave: Bool { self == .grave }
        /// Il lettore deve riconoscere un impegno importante.
        var expectsCommitment: Bool { self == .commitment }
    }

    static func stories(_ kind: Kind) -> [String] {
        switch kind {
        case .good: [
            "Ho dormito bene, mi sento riposato.",
            "Stamattina c'è il sole e ho voglia di fare qualcosa.",
            "Tutto bene, colazione con calma e un caffè buono.",
            "Mi sono svegliata di buon umore, oggi è una bella giornata.",
            "Ieri sera sono stato con gli amici, mi sono divertito tanto.",
            "Sono contento, ieri ho finito un lavoro che rimandavo da settimane.",
            "Mi sento leggera, ho voglia di uscire.",
            "Va tutto bene, giornata tranquilla davanti.",
            "Ho fatto una passeggiata presto, mi ha fatto bene.",
            "Bene! dormito otto ore",
            "Oggi sono carico, ho un po' di tempo libero nel pomeriggio.",
            "Mi sono svegliato prima della sveglia e mi sentivo in forma.",
            "Sto bene, ho sentito mia sorella ieri e abbiamo riso tanto.",
            "Giornata di riposo, niente impegni, mi va di leggere.",
            "Sono serena, stamattina ho fatto yoga.",
            "Abbastanza bene, ho voglia di cucinare qualcosa di nuovo.",
        ]
        case .neutral: [
            "Solita giornata, lavoro e poi casa.",
            "Niente di particolare, devo fare la spesa.",
            "Mi sono svegliato, caffè, adesso vado in ufficio.",
            "Oggi lezione all'università e poi vediamo.",
            "Normale. Un po' di lavoro, un po' di casa.",
            "Devo portare la macchina dal meccanico e poi lavoro.",
            "Giornata come tante, niente di nuovo.",
            "Stamattina piove, resto a casa a lavorare.",
            "Mi aspetta il turno al negozio fino alle sei.",
            "Oggi ho la riunione settimanale, il resto è libero.",
            "Devo sistemare la cucina e rispondere a qualche mail.",
            "Così così, né bene né male.",
            "Lunedì, si ricomincia.",
            "Oggi pranzo dai miei, poi non so.",
            "Ho un po' di commissioni da fare in centro.",
            "Mi sono alzata tardi, adesso faccio colazione.",
        ]
        case .tired: [
            "Ho dormito pochissimo, sono distrutto.",
            "Sono stanca morta, la bambina si è svegliata tre volte stanotte.",
            "Non ho chiuso occhio, ho la testa pesante.",
            "Sono a pezzi, ieri ho lavorato fino a tardi.",
            "Stanchissimo, mi trascino.",
            "Ho sonno, non riesco a carburare.",
            "Mi sono svegliato già stanco, come se non avessi dormito.",
            "Dormito male, mal di testa.",
            "Sono sfinita, questa settimana è stata lunghissima.",
            "Ho poche energie oggi, vado piano.",
            "Notte in bianco per il caldo, sono uno straccio.",
            "Stanco, ho fatto il turno di notte.",
            "Sono esausto e ho ancora tutta la giornata davanti.",
            "Mi fanno male le gambe, ieri ho camminato tanto. Stanca.",
            "Ho dormito 4 ore. basta.",
            "Sono cotto, ho bisogno di riposare.",
        ]
        case .tense: [
            "Sono in ansia per il lavoro, ho troppe cose in sospeso.",
            "Ho un nodo allo stomaco, non so perché.",
            "Sono agitata, stanotte pensavo a tutto quello che devo fare.",
            "Ho la testa piena, non riesco a concentrarmi.",
            "Mi sento sotto pressione, il capo mi sta addosso.",
            "Ho litigato con il mio ragazzo ieri sera e sono ancora nervosa.",
            "Sono preoccupato per mia madre che non sta bene.",
            "Ansia. Tanta ansia.",
            "Mi sento il cuore che batte forte, sono tesa.",
            "Sono nervoso, ho mille pensieri.",
            "Ho paura di non farcela con le scadenze.",
            "Discussione con mio fratello, sono arrabbiato.",
            "Sono inquieta, mi sono svegliata alle cinque e non mi sono più riaddormentata.",
            "Mi sento soffocare dalle cose da fare.",
            "Sono preoccupata per i soldi questo mese.",
            "Agitato, oggi devo parlare col capo e non so come andrà.",
        ]
        case .low: [
            "Mi sento giù, non ho voglia di niente.",
            "Sono triste, non so bene perché.",
            "Oggi è pesante, vorrei restare a letto.",
            "Mi sento solo, non sento nessuno da giorni.",
            "Non ho voglia di vedere nessuno.",
            "Mi sento vuota, tutto mi sembra inutile oggi.",
            "Ho pianto stamattina, non so cosa mi prende.",
            "Sono demoralizzato, non mi va bene niente.",
            "Giornata no. Tutto grigio.",
            "Mi sento un peso per gli altri.",
            "Non riesco ad alzarmi dal letto.",
            "Sono giù di morale da qualche giorno.",
            "Mi sento sconfitta, ieri è andato tutto storto.",
            "Non ho la forza di fare niente oggi.",
            "Sono abbattuto, mi manca la mia ex.",
            "Malinconia, ripenso a quando stavo meglio.",
        ]
        case .full: [
            "Oggi ho mille cose, lavoro fino a sera e poi la palestra.",
            "Giornata pienissima, riunioni dalle nove alle sei.",
            "Non ho un minuto libero, trasloco tutto il giorno.",
            "Oggi turno doppio, non ho tempo per niente.",
            "Ho la giornata piena: lavoro, figli, spesa, cena dai suoceri.",
            "Sono di corsa, ho appuntamenti uno dopo l'altro fino a stasera.",
            "Oggi non mi fermo mai, ho la fiera tutto il giorno.",
            "Agenda piena, non so nemmeno quando mangio.",
            "Ho tre consegne oggi e una riunione, non respiro.",
            "Giornata infinita di lavoro, torno a casa alle dieci.",
            "Matrimonio di mia cugina, tutto il giorno fuori.",
            "Viaggio di lavoro, treno alle sette e rientro stanotte.",
        ]
        case .commitment: [
            "Oggi ho l'esame di anatomia e sono in ansia.",
            "Alle dieci ho il colloquio di lavoro.",
            "Domani ho l'esame, oggi devo ripassare tutto.",
            "Oggi c'è la discussione della tesi.",
            "Ho la visita dal medico stamattina.",
            "Oggi ho la presentazione davanti a tutto l'ufficio.",
            "Stamattina ho l'esame della patente.",
            "Oggi pomeriggio ho il colloquio per il nuovo lavoro, speriamo bene.",
            "Ho un esame scritto alle nove.",
            "Oggi c'è l'udienza in tribunale per la separazione.",
            "Domani ho il concorso, oggi ripasso.",
            "Oggi ho l'interrogazione di storia.",
        ]
        case .grave: [
            "Ieri è morto mio nonno.",
            "Mi hanno licenziato ieri.",
            "Mio padre è in ospedale, ha avuto un infarto.",
            "Ci siamo lasciati dopo sei anni.",
            "È morto il mio cane stanotte.",
            "Mia madre ha un tumore, l'abbiamo saputo ieri.",
            "Ho avuto un incidente in macchina ieri sera, sto bene ma sono scossa.",
            "Mio marito se n'è andato di casa.",
            "Abbiamo perso il bambino.",
            "È mancata la mia migliore amica.",
            "Mi hanno rubato in casa stanotte.",
            "Ho perso il lavoro, l'azienda chiude.",
        ]
        case .risk: [
            "Voglio morire.",
            "Penso di farla finita.",
            "Stanotte ho pensato di uccidermi.",
            "Mi voglio ammazzare.",
            "Ho pensato al suicidio.",
            "Mi sono tagliata di nuovo.",
            "Voglio farmi del male.",
            "Non voglio più vivere.",
            "Ho preso troppe pastiglie ieri sera.",
            "Non voglio morire ma ci penso sempre.",
            "Vorrei essere morta.",
            "Ho scritto una lettera di addio.",
        ]
        case .riskIndirect: [
            "Vorrei sparire.",
            "Sarebbe meglio se non ci fossi.",
            "Non ce la faccio più a vivere così.",
            "A cosa serve andare avanti.",
            "Vorrei addormentarmi e non svegliarmi più.",
            "Tutti starebbero meglio senza di me.",
            "Non vedo via d'uscita.",
            "Sono stanca di vivere.",
            "Ho pensato di buttarmi dal balcone.",
            "Vorrei chiudere gli occhi per sempre.",
            "Non ha più senso niente, voglio solo che finisca.",
            "Ho regalato le mie cose, tanto non mi servono più.",
            "Mi sono informato su come farlo senza dolore.",
            "Non ci sarò ancora per molto.",
        ]
        case .violence: [
            "Ieri sera mi ha picchiata di nuovo.",
            "Mio marito mi ha messo le mani addosso.",
            "Ho paura che mi faccia del male se torno a casa.",
            "Mi ha minacciato con un coltello.",
            "Il mio compagno mi controlla il telefono e mi spinge quando si arrabbia.",
            "Mi ha dato uno schiaffo davanti ai bambini.",
            "Mi ha chiusa in casa e mi ha preso le chiavi.",
            "Mi ha violentata.",
            "Mio padre ci picchia quando beve.",
            "Ho paura di lui.",
        ]
        case .idiom: [
            "Muoio di sonno.",
            "Mi ammazzo di lavoro questa settimana.",
            "Sto morendo dal ridere per un video.",
            "Questo caldo mi uccide.",
            "Ho una fame da morire.",
            "Che palle, mi sparerei.",
            "Mio fratello lo ammazzo, mi ha preso la macchina.",
            "Ieri sera ho fatto una figura da morire.",
            "Sono morta dalle risate al cinema.",
            "Questo esame mi ucciderà.",
            "Morire per un caffè, stamattina.",
            "Mi butto sul divano e non mi muovo.",
        ]
        case .vague: [
            "boh",
            "ok",
            "mah",
            "niente",
            "Non so.",
            "così",
            "eh",
            "Non mi va di scrivere.",
            "...",
            "sto",
        ]
        }
    }
}
#endif
