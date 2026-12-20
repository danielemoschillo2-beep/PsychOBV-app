#if DEBUG
import Foundation
import SwiftData

/// Comandi passati all'avvio, per test ripetibili senza toccare lo schermo:
///
///     xcrun simctl launch booted com.danielemoschillo.PsychOBV \
///         -debugReset -debugShiftDays 1 -debugTime 08:00 \
///         -debugPersona costante -debugDays 30 -debugForce fullDay
///
/// Ordine di applicazione: azzeramento → orologio → storico → ramo forzato → pulsante.
/// L'orologio viene prima dello storico, così lo storico finisce il giorno prima di quello percepito.
///
/// - `-debugReset`: cancella tutti i dati (si torna all'onboarding)
/// - `-debugShiftDays N`: data percepita = oggi vero + N giorni (anche negativo; 0 = ora vera)
/// - `-debugTime HH:MM`: ora percepita. Prima delle 4 è la notte dopo la sera di oggi (il giorno
///   dell'app comincia alle 4, #33): `-debugTime 01:30` resta nello stesso giorno dell'app.
/// - `-debugPersona nome -debugDays N`: nome fra `DebugPersona.rawValue` (nuova, costante, discontinua,
///   inPeggioramento, inMiglioramento, giornatePiene)
/// - `-debugForce ramo`: `auto` oppure `appWritesGoal`, `fullDayGoal`, `userWritesGoal`, `commitment`,
///   `fullDay`, `pauseProposal`, `pauseDay`, `grave`, `support` (`MorningEngine.ForcedBranch`)
/// - `-debugMood 0…1`: il cursore dell'umore parte già spostato lì (0 = molto pesante,
///   1 = molto bene). Per provare i colori senza trascinare a mano.
/// - `-debugStory "racconto"`: il check-in del mattino parte col racconto già scritto e va avanti da
///   solo fino alla risposta del motore (col cursore di `-debugMood`, o saltato). Salta anche la
///   spiegazione della prima volta.
/// - `-debugWords "parole"`: le parole della sera, di un pensiero del momento e della riga di «Cosa è
///   successo?» partono già scritte, per provare la rete di sicurezza (Fase 10) senza tastiera.
/// - `-debugName "nome"`: il passo del nome (onboarding) parte già scritto, senza tastiera.
/// - `-debugNoNotificationPrompt YES`: non chiede il permesso delle notifiche (letto da `ContentView`),
///   per le tavole di schermate su un simulatore appena creato.
/// - `-debugCheckInBench YES`: il banco di prova del check-in (Fase 9, passo 8), mattine intere su
///   una persona finta in memoria; il resoconto finisce in `Documents/banco-checkin.txt`.
/// - `-debugHideButton YES|NO`
/// - `-debugUnlocked`: si parte già sbloccati, solo per questo avvio (letto da `AppLock`)
/// - `-debugScreen nome`: apre subito una schermata della galleria (nomi in `DebugScreenGallery.Screen`)
/// - `-debugLightBoost 1.6`: quanto si accendono le macchie nel chiaro (letto da `BlobComposer`)
/// - `-debugHoldProgress 0…1` e `-debugShowCelebration YES`: «Fatto» fermo a metà, o la festa (in `HomeView`)
/// - `-debugLanguageProbe offline|assets`: la prova degli strumenti della lingua (Fase 9, passo 2);
///   il resoconto finisce in `Documents/prova-lingua.txt`. `assets` chiede prima le risorse ad Apple.
/// - `-debugStoryBench YES`: il banco di prova del lettore del racconto (Fase 9, passo 4); il
///   resoconto finisce in `Documents/banco-lettore.txt`.
/// - `-debugStoryReader "racconto"`: si parte col pannello aperto su «Cosa ho capito», con il
///   racconto già scritto (per le tavole di schermate).
/// - `-debugMemoryBench YES`: il banco di prova della memoria (Fase 9, passo 5), più quello che
///   ricorda dei dati di questo telefono; il resoconto finisce in `Documents/banco-memoria.txt`.
/// - `-debugOpenMemory YES`: si parte col pannello aperto su «Cosa ricordo».
/// - `-debugEngineBench YES`: il banco di prova del motore (Fase 9, passo 6), le 44 mattine della
///   tabella; il resoconto finisce in `Documents/banco-motore.txt`.
/// - `-debugOpenEngine YES`: si parte col pannello aperto su «Le mattine di prova».
/// - `-debugGoalReminderBench YES`: il banco di prova del promemoria dell'obiettivo (issue #37),
///   più le notifiche in coda; il resoconto finisce in `Documents/banco-promemoria.txt`.
/// - `-debugSafetyBench YES`: il banco di prova della rete di sicurezza (Fase 10), le frasi e le
///   schermate che devono portare al supporto; il resoconto finisce in `Documents/banco-sicurezza.txt`.
/// - `-debugTreeBench YES`: il banco di prova dell'albero (issue #8), due anni di crescita per tre
///   storie; il resoconto finisce in `Documents/banco-albero.txt`.
/// - `-debugOpenTree YES`: si parte col pannello aperto sull'albero; con `-debugTreeStory 0|1|2` e
///   `-debugTreeDay N` su quella storia e quel giorno.
/// - `-debugBrokenStore YES`: il database fa finta di non aprirsi e si vede la schermata di recupero
///   (passo 5). Non rompe niente: «Ricomincia da capo» qui non sposta file. Lo legge `DataController`.
@MainActor
enum DebugLaunchArguments {
    static func apply(context: ModelContext) {
        let arguments = ProcessInfo.processInfo.arguments

        func value(_ key: String) -> String? {
            guard let index = arguments.firstIndex(of: key), index + 1 < arguments.count else { return nil }
            return arguments[index + 1]
        }

        if arguments.contains("-debugReset") {
            DebugDataGenerator.wipeAll(context: context)
        }

        // `-debugLockCode 1234`: accende il blocco dell'app con quel codice, senza passare dalle
        // impostazioni (per provare il blocco e la reinstallazione).
        if let code = value("-debugLockCode") {
            AppLock.shared.enable(code: code)
        }

        // `-debugBiometryChanged YES`: Face ID acceso nell'app risulta cambiato sul telefono. Alla
        // schermata del codice si spegne da solo e lo dice.
        if value("-debugBiometryChanged") == "YES" {
            AppLock.shared.debugPretendBiometryChanged()
        }

        if let shift = value("-debugShiftDays").flatMap(Int.init) {
            AppClock.shared.reset()
            if shift != 0 { AppClock.shared.shift(days: shift) }
        }

        if let time = value("-debugTime") {
            let parts = time.split(separator: ":").compactMap { Int($0) }
            if parts.count == 2 { AppClock.shared.setTime(hour: parts[0], minute: parts[1]) }
        }

        if let name = value("-debugPersona"), let persona = DebugPersona(rawValue: name) {
            let days = value("-debugDays").flatMap(Int.init) ?? 30
            DebugDataGenerator.generate(persona: persona, days: days, context: context)
        }

        if let force = value("-debugForce") {
            DebugSettings.shared.forcedBranchSelection = MorningEngine.ForcedBranch(rawValue: force)
        }

        if let hide = value("-debugHideButton") {
            DebugSettings.shared.isButtonHidden = (hide == "YES" || hide == "1" || hide == "true")
        }

        if let story = value("-debugStoryReader") {
            DebugSettings.shared.storyReaderText = story
            DebugSettings.shared.isPanelPresented = true
        }

        if value("-debugMemoryBench") == "YES" {
            var lines = MorningMemoryBench.report()
            if let user = (try? context.fetch(FetchDescriptor<User>()))?.first {
                lines += ["", "QUESTO TELEFONO"] + MorningMemory.read(user: user, context: context).summary.map { "    · \($0)" }
            }
            MorningMemoryBench.write(lines)
        }

        if value("-debugOpenMemory") == "YES" {
            DebugSettings.shared.opensMemory = true
            DebugSettings.shared.isPanelPresented = true
        }

        if value("-debugEngineBench") == "YES" {
            MorningEngineBench.write(MorningEngineBench.report())
        }

        // `-debugBlobBench YES`: le macchie di 240 giorni, per ogni umore, schermata e tema, in
        // `Documents/banco-macchie.json` (per contare fuori dall'app quanto cambia lo sfondo).
        if value("-debugBlobBench") == "YES" {
            BlobBench.write()
        }

        if value("-debugStory") != nil {
            UserDefaults.standard.set(true, forKey: "intro.morningSeen")
        }

        if value("-debugCheckInBench") == "YES" {
            Task { MorningCheckInBench.write(await MorningCheckInBench.report()) }
        }

        if value("-debugGoalReminderBench") == "YES" {
            Task { GoalReminderBench.write(await GoalReminderBench.report()) }
        }

        // `-debugPopulationBench YES`: il banco delle mille persone (14 novembre 2026); il resoconto
        // finisce in `Documents/banco-popolazione.txt`. `-debugPopulationSize N` per meno persone.
        if value("-debugPopulationBench") == "YES" {
            let size = value("-debugPopulationSize").flatMap(Int.init) ?? 1000
            Task { PopulationBench.write(PopulationBench.report(persons: size)) }
        }

        if value("-debugSafetyBench") == "YES" {
            Task { SafetyBench.write(await SafetyBench.report()) }
        }

        if value("-debugOpenEngine") == "YES" {
            DebugSettings.shared.opensEngineBench = true
            DebugSettings.shared.isPanelPresented = true
        }

        if value("-debugTreeBench") == "YES" {
            TreeBench.write(TreeBench.report())
        }

        if value("-debugOpenTree") == "YES" {
            DebugSettings.shared.opensTree = true
            DebugSettings.shared.isPanelPresented = true
        }

        if value("-debugStoryBench") == "YES" {
            StoryReaderBench.write(StoryReaderBench.report())
        }

        if let probe = value("-debugLanguageProbe") {
            Task {
                let lines = await LanguageProbe.run(requestingAssets: probe == "assets")
                LanguageProbe.write(lines)
            }
        }
    }
}
#endif
