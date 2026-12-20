#if DEBUG
import SwiftUI
import SwiftData

/// La Home vera, su un database finto in memoria, con la combinazione di umori che si vuole:
/// serve a confrontare gli sfondi senza rifare check-in e sere.
///
///     xcrun simctl launch booted com.danielemoschillo.PsychOBV \
///         -debugBackdrop "leggero,pesante,pieno" -debugHideButton YES
///
/// Ordine: mattino, sera di ieri, pensiero del momento; `-` per «niente». Un quarto valore
/// facoltativo è la posizione del cursore del mattino (0…1); un quinto, la sera di **oggi** già
/// fatta (da lì la Home ha il colore della sera): `"leggero,pesante,-,0.8,pesante"`.
/// Con `-debugGoal "testo"` l'obiettivo di oggi è quel testo (per provare obiettivi lunghi).
@MainActor
struct DebugBackdropScenario {
    let container: ModelContainer
    let user: User

    /// Calcolato una volta sola: `ContentView` rilegge il corpo spesso, e ogni volta avrebbe
    /// creato un database nuovo.
    static let current: DebugBackdropScenario? = fromArguments

    private static var fromArguments: DebugBackdropScenario? {
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: "-debugBackdrop"), index + 1 < arguments.count else { return nil }
        let parts = arguments[index + 1].split(separator: ",").map { String($0).trimmingCharacters(in: .whitespaces) }
        func mood(_ i: Int) -> MoodColor? {
            guard i < parts.count else { return nil }
            return switch parts[i] {
            case "leggero": .leggero
            case "pesante": .pesante
            case "pieno": .pieno
            case "nonSaprei": .nonSaprei
            default: nil
            }
        }
        let valence = parts.count > 3 ? Double(parts[3]) : nil
        return DebugBackdropScenario(morning: mood(0), evening: mood(1), moment: mood(2), valence: valence,
                                     tonight: mood(4))
    }

    init(morning: MoodColor?, evening: MoodColor?, moment: MoodColor?, valence: Double?,
         tonight: MoodColor? = nil) {
        let schema = Schema([User.self, MoodEntry.self, DailyGoal.self,
                             StreakRecord.self, KeywordLog.self, GoalTemplate.self])
        container = try! ModelContainer(
            for: schema,
            configurations: [ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)]
        )
        let context = container.mainContext
        let user = User(creationDate: AppClock.shared.now, authMethod: .local)
        context.insert(user)
        self.user = user

        let now = AppClock.shared.now
        let today = AppClock.shared.today
        context.insert(DailyGoal(userID: user.id, date: today,
                                 goalText: UserDefaults.standard.string(forKey: "debugGoal")
                                     ?? "Scrivi a qualcuno che non senti da tempo.",
                                 category: nil, generationMode: .direct, templateID: nil))
        context.insert(StreakRecord(userID: user.id, currentStreak: 7, longestStreak: 12, weekStartDate: today))
        if let morning {
            let defaultValence: Double = switch morning {
            case .leggero: 0.8
            case .pesante: 0.2
            default: 0.5
            }
            context.insert(MoodEntry(userID: user.id, timestamp: now, type: .morningStory,
                                     color: morning, freeText: "Ho dormito bene",
                                     valence: morning == .pieno ? nil : (valence ?? defaultValence)))
        }
        if let evening, let yesterday = Calendar.current.date(byAdding: .hour, value: -12, to: today) {
            context.insert(MoodEntry(userID: user.id, timestamp: yesterday, type: .eveningReflection,
                                     color: evening, freeText: nil))
        }
        if let moment {
            context.insert(MoodEntry(userID: user.id, timestamp: now, type: .moment, color: moment,
                                     freeText: nil, valence: moment == .pieno ? nil : 0.5))
        }
        if let tonight {
            context.insert(MoodEntry(userID: user.id, timestamp: now.addingTimeInterval(1),
                                     type: .eveningReflection, color: tonight, freeText: nil,
                                     valence: tonight == .leggero ? 0.8 : tonight == .pesante ? 0.2 : nil))
        }
        try? context.save()
    }

    var view: some View {
        HomeView(user: user).modelContainer(container)
    }
}
#endif
