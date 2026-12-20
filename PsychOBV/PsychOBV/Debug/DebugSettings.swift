#if DEBUG
import Foundation
import Observation

/// Impostazioni degli strumenti di sviluppo. Esistono solo nelle build `DEBUG`:
/// nella versione consegnata questo file non viene nemmeno compilato.
@Observable
final class DebugSettings {
    static let shared = DebugSettings()

    /// Cresce a ogni modifica fatta dal pannello (dati generati, azzerati, giorno rifatto):
    /// il router lo usa per ricostruire le schermate da zero.
    private(set) var dataVersion = 0

    var isButtonHidden: Bool {
        didSet { UserDefaults.standard.set(isButtonHidden, forKey: Keys.hideButton) }
    }

    /// Il ramo del check-in scelto nel pannello. `nil` = decide il motore.
    var forcedBranchSelection: MorningEngine.ForcedBranch? {
        didSet { UserDefaults.standard.set(forcedBranchSelection?.rawValue, forKey: Keys.forcedOutcome) }
    }

    var isPanelPresented = false

    /// Con `-debugStoryReader "racconto"` il pannello si apre già su «Cosa ho capito», con
    /// questo racconto scritto. Il pannello lo legge una volta e lo svuota.
    var storyReaderText: String?

    /// Con `-debugOpenMemory YES` il pannello si apre già su «Cosa ricordo».
    var opensMemory = false

    /// Con `-debugOpenEngine YES` il pannello si apre già su «Le mattine di prova».
    var opensEngineBench = false
    /// `-debugOpenTree YES`: il pannello si apre sull'albero (issue #8).
    var opensTree = false

    private init() {
        isButtonHidden = UserDefaults.standard.bool(forKey: Keys.hideButton)
        forcedBranchSelection = UserDefaults.standard.string(forKey: Keys.forcedOutcome)
            .flatMap { MorningEngine.ForcedBranch(rawValue: $0) }
    }

    static var forcedBranch: MorningEngine.ForcedBranch? { shared.forcedBranchSelection }

    /// `-debugBrokenStore YES`: il database fa finta di non aprirsi, e si vede la schermata di
    /// recupero (passo 5). Lo legge `DataController` all'avvio, prima di tutto il resto, quindi
    /// viene dagli argomenti e non dalle impostazioni salvate. «Ricomincia da capo» lo spegne.
    static var simulatesBrokenStore: Bool = {
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: "-debugBrokenStore"), index + 1 < arguments.count else { return false }
        return arguments[index + 1] == "YES"
    }()

    func dataDidChange() { dataVersion += 1 }

    private enum Keys {
        static let hideButton = "debug.hideButton"
        static let forcedOutcome = "debug.forcedOutcome"
    }
}

extension CheckInOutcome {
    var debugLabel: String {
        switch self {
        case .appWritesGoal: "3c"
        case .userWritesGoal: "3d"
        case .fullDay: "giornata piena"
        case .pauseDay: "giorno libero"
        case .pauseProposed: "pausa proposta"
        case .commitment: "oggi c'è già"
        case .grave: "fatto grave"
        case .support: "supporto"
        }
    }
}

extension MoodColor {
    var debugLabel: String {
        switch self {
        case .leggero: "leggera"
        case .pesante: "pesante"
        case .pieno: "piena"
        case .nonSaprei: "non saprei"
        }
    }
}

extension GoalGenerationMode {
    var debugLabel: String {
        switch self {
        case .direct: "app"
        case .choice: "scelta"
        case .accommodation: "piena"
        case .pause: "pausa"
        case .userWritten: "scritto"
        }
    }
}
#endif
