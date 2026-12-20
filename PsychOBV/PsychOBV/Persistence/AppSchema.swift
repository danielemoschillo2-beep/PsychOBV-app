import Foundation
import SwiftData

/// La forma del database, versione per versione (passo 5 di `piano-1.0.md`, 4 novembre 2026).
///
/// Un aggiornamento dell'app non deve mai perdere i dati di chi la usa. Per questo ogni forma del
/// database ha una versione, e fra una versione e l'altra c'è un passaggio scritto: SwiftData sa
/// da dove parte il telefono e porta i dati fino alla versione di adesso.
///
/// **La versione 1** è il database com'era il 4 novembre 2026, quando si è cominciato a contare.
/// **La versione di adesso** sono i modelli in `Models/`, e il resto dell'app li chiama coi nomi
/// di sempre (`User`, `MoodEntry`…) grazie ai `typealias` in cima a ogni file.
///
/// **Per cambiare un modello** (un campo nuovo, uno tolto, uno che cambia tipo):
/// 1. si fotografa la versione di adesso in un file fermo, coi soli campi salvati (come
///    `Persistence/SchemaV1.swift`), e quella non si tocca più;
/// 2. i modelli di `Models/` passano alla versione nuova (`extension SchemaV3`, `typealias`), e
///    lì si cambia;
/// 3. in `AppMigrationPlan` si aggiunge la versione nuova a `schemas` e un passaggio a `stages`:
///    `.lightweight` se basta (un campo facoltativo in più, un campo tolto), `.custom` se i dati
///    vanno trasformati a mano;
/// 4. si prova sul simulatore delle prove: si installa la versione di prima, si creano dei dati
///    (`-debugPersona`), ci si installa sopra quella nuova, e i dati devono esserci tutti.
///
/// Mai cambiare un modello di una versione già uscita: un telefono con la versione vecchia non
/// saprebbe più aprire i suoi dati, e vedrebbe la schermata di recupero.
/// **La versione 2** (14 novembre 2026, passo 6): come la 1, più il nome nel profilo
/// (`User.nameCiphertext`, cifrato). La versione 1, ferma, sta in `Persistence/SchemaV1.swift`.
enum SchemaV2: VersionedSchema {
    static let versionIdentifier = Schema.Version(2, 0, 0)

    static var models: [any PersistentModel.Type] {
        [User.self, MoodEntry.self, DailyGoal.self, StreakRecord.self, KeywordLog.self, GoalTemplate.self]
    }
}

/// I passaggi da una versione del database all'altra, in ordine.
enum AppMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { [SchemaV1.self, SchemaV2.self] }

    /// Dalla 1 alla 2 si aggiunge solo un campo facoltativo, vuoto: niente da trasformare a mano.
    static var stages: [MigrationStage] {
        [.lightweight(fromVersion: SchemaV1.self, toVersion: SchemaV2.self)]
    }
}

/// La versione che usa l'app adesso.
typealias CurrentSchema = SchemaV2
