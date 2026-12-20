//
//  ContentView.swift
//  PsychOBV
//
//  Created by Daniele Moschillo on 01/09/2026.
//

import SwiftUI
import SwiftData

/// Router principale:
/// nessun profilo → onboarding; giornata senza risposta → check-in del mattino;
/// di sera, se la riflessione non è ancora fatta → check-in della sera; altrimenti Home.
struct ContentView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase
    @Query private var users: [User]
    @Query private var goals: [DailyGoal]

    @State private var checkInJustFinished = false
    /// Il mattino è aperto: resta aperto fino alla sua fine, anche se nel frattempo il giorno è
    /// già salvato. Serve al supporto (Fase 9), che si salva appena compare: senza, salvando si
    /// passerebbe alla Home prima che la persona l'abbia letto.
    @State private var morningOpen = false
    /// La scelta della sera dell'onboarding fatto tardi è appena stata fatta (issue #21).
    @State private var lateStartJustFinished = false
    @State private var eveningJustFinished = false
    /// La sera è aperta: resta aperta fino a «Chiudi», anche se nel frattempo la riflessione
    /// è già salvata (altrimenti salvando si salterebbe «Buonanotte»).
    @State private var eveningOpen = false
    /// Si aggiorna quando l'app torna in primo piano (anche dal tocco sul promemoria della
    /// sera): il router rivaluta se nel frattempo è diventata sera.
    @State private var lastActivation = Date.now
    /// Il giorno percepito. Cambia alle 4 di mattina (anche con l'app aperta, issue #33) e al
    /// ritorno in primo piano: da lì tutto si ricostruisce, e il passaggio di giornata rivaluta
    /// il giorno chiuso. Fino alle 4 è ancora ieri.
    @State private var perceivedDay = AppClock.shared.today
    #if DEBUG
    /// Uscita dalla Home finta di `-debugBackdrop` (vedi `body`).
    @State private var leftBackdrop = false
    /// Uscita dalla schermata di `-debugScreen` («Chiudi»).
    @State private var leftLaunchScreen = false
    #endif

    var body: some View {
        #if DEBUG
        // La Home finta di `-debugBackdrop` resta solo finché non si tocca niente dal pannello
        // di test: azzerare, generare uno storico o spostare la data riportano all'app vera.
        if let scenario = DebugBackdropScenario.current, !leftBackdrop {
            scenario.view
                .onChange(of: refreshKey) { leftBackdrop = true }
        } else if let screen = DebugScreenGallery.launchScreen, !leftLaunchScreen {
            DebugScreenGallery.launchView(screen) { leftLaunchScreen = true }
        } else {
            router
        }
        #else
        router
        #endif
    }

    private var router: some View {
        Group {
            if let user = users.first {
                if (hasAnsweredToday || checkInJustFinished) && !morningOpen {
                    if showsEvening(for: user) {
                        EveningCheckInContainerView(user: user) {
                            eveningOpen = false
                            eveningJustFinished = true
                        }
                        .onAppear { eveningOpen = true }
                        .transition(.opacity)
                    } else {
                        HomeView(user: user)
                            .transition(.opacity)
                    }
                } else if FirstDay.isLateStart(user: user) {
                    // Onboarding finito dopo le 18: niente mattino e niente obiettivo per oggi.
                    // Prima la scelta (domani, o già stasera), poi la Home con «Domani».
                    if lateStartJustFinished || FirstDay.lateStartHandled() {
                        HomeView(user: user)
                            .transition(.opacity)
                    } else {
                        LateStartFlowView(user: user) {
                            withAnimation(.easeInOut(duration: 0.5)) { lateStartJustFinished = true }
                        }
                    }
                } else {
                    MorningCheckInContainerView(user: user) {
                        checkInJustFinished = true
                        morningOpen = false
                    }
                    .onAppear { morningOpen = true }
                }
            } else {
                OnboardingContainerView(onFinished: {})
            }
        }
        // Cambiare data o dati dal pannello di test ricostruisce le schermate da zero,
        // come se l'app fosse appena stata aperta.
        .id(refreshKey)
        .animation(.easeInOut(duration: 0.5), value: eveningJustFinished)
        .onChange(of: refreshKey) {
            checkInJustFinished = false
            morningOpen = false
            lateStartJustFinished = false
            eveningJustFinished = false
            eveningOpen = false
        }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            lastActivation = .now
            // Dentro Parliamone il giorno non cambia sotto i piedi: arriva quando si chiude.
            guard !TalkSession.isOpen else { return }
            perceivedDay = AppClock.shared.today
        }
        // Le 4 con l'app aperta: il giorno cambia senza che la si riapra. Si aspetta quell'ora
        // a pezzi di un'ora al massimo, così un cambio d'orologio o di fuso non la fa sbagliare.
        .task(id: perceivedDay) {
            while !Task.isCancelled {
                let wait = AppClock.end(of: perceivedDay).timeIntervalSince(AppClock.shared.now)
                try? await Task.sleep(for: .seconds(wait > 0 ? min(wait + 1, 3600) : 60))
                guard !Task.isCancelled else { return }
                // Dentro Parliamone si aspetta: il giorno nuovo arriva quando si chiude.
                if AppClock.shared.today != perceivedDay, !TalkSession.isOpen {
                    perceivedDay = AppClock.shared.today
                    return
                }
            }
        }
        // L'avviso di sistema della mezzanotte: da solo non cambia più niente (fino alle 4 è
        // ancora ieri), ma lo manda anche il pannello di test per far scattare il giorno.
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in
            guard !TalkSession.isOpen else { return }
            perceivedDay = AppClock.shared.today
        }
        .onReceive(NotificationCenter.default.publisher(for: .talkSessionEnded)) { _ in
            perceivedDay = AppClock.shared.today
        }
        .task(id: users.first?.id) {
            guard let user = users.first else { return }
            #if DEBUG
            // `-debugNoNotificationPrompt YES`: su un simulatore nuovo la richiesta dei permessi
            // coprirebbe le schermate delle tavole.
            guard !UserDefaults.standard.bool(forKey: "debugNoNotificationPrompt") else { return }
            #endif
            await NotificationManager.requestPermissionIfNeeded()
            NotificationManager.reschedule(for: user, context: modelContext)
        }
    }

    /// Una volta per sera, dopo il mattino. Non subito dopo un check-in del mattino fatto
    /// di sera nella stessa apertura: mattino e sera uno dietro l'altro sarebbero troppo.
    private func showsEvening(for user: User) -> Bool {
        _ = lastActivation
        guard !eveningJustFinished else { return false }
        // Prima di Parliamone: la pagina di supporto della sera (Fase 10) sta dentro la sera, e al
        // rientro dal 112 o da un messaggio la sera deve restare aperta, con la pagina.
        if eveningOpen { return true }
        // Chi è dentro Parliamone ed esce un attimo (il 112, un messaggio) al rientro deve
        // ritrovarla, non trovarsi davanti la sera (issue #30).
        guard !TalkSession.isOpen else { return false }
        guard !checkInJustFinished else { return false }
        let today = AppClock.shared.today
        return EveningSchedule.isEvening(now: AppClock.shared.now, user: user)
            && !EveningSchedule.wasSkipped(today: today)
            && !EveningSchedule.isDone(today: today, user: user, context: modelContext)
    }

    /// Cambiando questa chiave le schermate si ricostruiscono da zero, come a un'apertura:
    /// è così che il cambio di giorno (e i dati del pannello di test) arrivano ovunque.
    private var refreshKey: String {
        #if DEBUG
        "\(perceivedDay.timeIntervalSince1970)-\(AppClock.shared.offset)-\(DebugSettings.shared.dataVersion)"
        #else
        "\(perceivedDay.timeIntervalSince1970)"
        #endif
    }

    /// La giornata ha già una risposta — anche «nessun obiettivo» e «giorno di pausa»
    /// sono risposte, non assenze.
    private var hasAnsweredToday: Bool {
        let today = AppClock.shared.today
        return goals.contains { $0.date == today }
    }
}

#Preview {
    ContentView()
        .modelContainer(for: [User.self, MoodEntry.self, DailyGoal.self, StreakRecord.self, KeywordLog.self, GoalTemplate.self], inMemory: true)
}
