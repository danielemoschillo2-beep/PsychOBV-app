//
//  PsychOBVApp.swift
//  PsychOBV
//
//  Created by Daniele Moschillo on 01/09/2026.
//

import SwiftUI
import SwiftData

@main
struct PsychOBVApp: App {
    init() {
        // Prima di tutto il resto: chi legge il Keychain deve trovarlo già pulito.
        FreshInstall.clearLeftovers()
        DataExport.removeFiles()
        #if DEBUG
        DebugLaunchArguments.apply(context: DataController.shared.container.mainContext)
        #endif
    }

    var body: some Scene {
        WindowGroup {
            AppRoot()
        }
    }
}

/// Il blocco dell'app sta davanti a tutto (Fase 8); dietro, l'app, oppure la schermata di
/// recupero se i dati non si aprono (passo 5). Il database lo dà `DataController`: quando un
/// nuovo tentativo riesce cambia, e le schermate lo ritrovano da sole.
private struct AppRoot: View {
    @Environment(\.scenePhase) private var scenePhase
    private let data = DataController.shared

    var body: some View {
        content
            .modelContainer(data.container)
            // Il database protetto non si legge a telefono bloccato: appena si sblocca, o appena
            // l'app torna davanti, si riprova da soli (vedi `DataController`).
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.protectedDataDidBecomeAvailableNotification)) { _ in
                data.retry()
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { data.retry() }
            }
    }

    @ViewBuilder
    private var content: some View {
        // In sviluppo gli strumenti di test restano sopra, così si possono usare anche ad app bloccata.
        #if DEBUG
        LockGate { screens }
            .debugOverlay()
            .appTextScale()
        #else
        LockGate { screens }
            .appTextScale()
        #endif
    }

    @ViewBuilder
    private var screens: some View {
        if data.problem == nil {
            ContentView()
        } else {
            DataRecoveryView(onRetry: { data.retry() }, onStartOver: { data.startOver() })
        }
    }
}
