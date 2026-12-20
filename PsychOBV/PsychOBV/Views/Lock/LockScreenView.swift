import SwiftUI
import SwiftData
import UIKit

/// La schermata di blocco: il codice dell'app, o Face ID. Copre tutto finché non si sblocca.
/// Schermata **non presente nel design consegnato**: copy di test.
struct LockScreenView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.colorScheme) private var colorScheme

    private var lock: AppLock { .shared }
    @State private var mistakes = 0
    @State private var confirmForgot = false
    /// Cambia quando un'attesa finisce: la schermata si ridisegna e il tastierino torna vivo.
    @State private var waitsEnded = 0

    var body: some View {
        let _ = waitsEnded
        ZStack {
            AppColors.background.ignoresSafeArea()

            MoodBlobBackground(
                blobs: [.settingsBlob(dark: colorScheme == .dark)],
                blendMode: colorScheme == .dark ? .screen : .multiply
            )

            VStack(spacing: 0) {
                Spacer(minLength: 40)

                VStack(spacing: 10) {
                    Text("Scrivi il tuo codice")
                        .font(.app(28, weight: .medium, relativeTo: .title2))
                        .fixedSize(horizontal: false, vertical: true)
                        .tracking(-0.8)
                        .foregroundStyle(AppColors.ink)
                    waitingNote
                }
                .padding(.bottom, 40)

                PinPad(
                    mistakes: mistakes,
                    isDisabled: lock.isWaiting,
                    biometryName: lock.usesBiometrics ? AppLock.biometryName : nil,
                    onBiometry: { Task { await lock.unlockWithBiometrics() } },
                    onComplete: { code in
                        if !lock.unlock(with: code) { mistakes += 1 }
                    }
                )

                Spacer(minLength: 24)

                Button("Ho dimenticato il codice") { confirmForgot = true }
                    .font(.app(15))
                    .foregroundStyle(AppColors.smallText(0.45))
                    .padding(.bottom, 28)
            }
            .padding(.horizontal, AppSpacing.screenHorizontal)
        }
        .confirmationDialog("Hai dimenticato il codice?", isPresented: $confirmForgot, titleVisibility: .visible) {
            Button("Cancella tutto e ricomincia", role: .destructive) {
                DataReset.eraseEverything(context: modelContext)
            }
        } message: {
            Text("Il codice non si può recuperare: i tuoi dati stanno solo su questo telefono. L'unico modo per rientrare è cancellare tutto e ricominciare dall'inizio.")
        }
        .task {
            // Face ID parte da solo, appena si arriva. Il codice resta lì sotto.
            await lock.unlockWithBiometrics()
        }
        .task(id: lock.lockedOutUntil) {
            guard lock.isWaiting else { return }
            while lock.isWaiting {
                try? await Task.sleep(for: .seconds(1))
                if Task.isCancelled { return }
            }
            waitsEnded += 1
        }
    }

    /// Dopo troppi codici sbagliati: quanto manca, aggiornato ogni secondo.
    @ViewBuilder
    private var waitingNote: some View {
        if lock.lockedOutUntil != nil, lock.isWaiting {
            // I secondi li dà il blocco, non l'orologio del telefono: spostare l'ora non li cambia.
            TimelineView(.periodic(from: .now, by: 1)) { _ in
                let seconds = Int(lock.waitRemaining.rounded(.up))
                Text(seconds > 0
                     ? "Troppi tentativi. Riprova tra \(Self.duration(seconds))."
                     : "Puoi riprovare.")
                    .font(.app(15))
                    .foregroundStyle(AppColors.smallText(0.55))
                    .multilineTextAlignment(.center)
            }
        } else if lock.failedAttempts > 0 {
            Text("Codice sbagliato.")
                .font(.app(15))
                .foregroundStyle(AppColors.smallText(0.55))
        } else if lock.biometricsChanged {
            // Face ID del telefono non è più quello di quando è stato acceso qui (vedi `AppLock`).
            Text("\(AppLock.biometryName ?? "Face ID") è cambiato su questo telefono, quindi qui l'ho spento. Puoi riaccenderlo dalle impostazioni.")
                .font(.app(15))
                .foregroundStyle(AppColors.smallText(0.55))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        } else {
            Text(" ").font(.app(15))
        }
    }

    private static func duration(_ seconds: Int) -> String {
        if seconds < 60 { return seconds == 1 ? "1 secondo" : "\(seconds) secondi" }
        let minutes = Int((Double(seconds) / 60).rounded(.up))
        return minutes == 1 ? "1 minuto" : "\(minutes) minuti"
    }
}

/// Mette il blocco davanti all'app. Quando l'app non è in primo piano (selettore delle app,
/// Centro di controllo) e il blocco è acceso, copre anche lo schermo: così nell'anteprima
/// del selettore non si legge niente.
///
/// Il blocco non sta insieme al resto dell'app ma in una **finestra tutta sua**: le schermate
/// che si aprono a tutto schermo (impostazioni, pensiero del momento, check-in) coprono
/// qualunque cosa stia nella schermata principale, e il blocco finiva lì sotto. Uscendo
/// dall'app con le impostazioni aperte si rientrava senza codice.
struct LockGate<Content: View>: View {
    @ViewBuilder let content: Content

    @Environment(\.scenePhase) private var scenePhase
    private var lock: AppLock { .shared }
    /// La schermata del codice è già davanti. All'avvio col blocco acceso l'app sotto non si
    /// disegna prima: per un paio di fotogrammi, mentre iOS sfuma la schermata di avvio, si
    /// intravedeva (visto registrando l'avvio, 10 novembre 2026).
    @State private var isCovered = false

    var body: some View {
        ZStack {
            if lock.isLocked && !isCovered {
                AppColors.background.ignoresSafeArea()
            } else {
                content
            }
        }
            .accessibilityHidden(lock.isLocked)
            .onAppear(perform: update)
            .onChange(of: lock.isLocked) { _, _ in update() }
            .onChange(of: scenePhase) { _, phase in
                switch phase {
                case .background: lock.didEnterBackground()
                case .active: lock.didBecomeActive()
                default: break
                }
                update()
            }
    }

    private func update() {
        if lock.isLocked {
            LockOverlayWindow.show(LockScreenView(), isLock: true)
        } else if lock.isEnabled && scenePhase != .active {
            LockOverlayWindow.show(PrivacyCover())
        } else {
            LockOverlayWindow.hide()
        }
        // Un giro dopo: a quel punto la finestra del blocco è sullo schermo, e l'app può
        // disegnarsi là sotto. Se la finestra non c'è ancora si riprova al prossimo cambio.
        if !isCovered, !lock.isLocked || LockOverlayWindow.isShowing {
            DispatchQueue.main.async { isCovered = true }
        }
    }
}

/// La finestra che tiene il blocco sopra ogni altra cosa.
@MainActor
enum LockOverlayWindow {
    private static var window: UIWindow?
    /// La finestra dell'app, da rimettere al suo posto quando il blocco se ne va.
    private static var previousKey: UIWindow?
    /// `true` se quello che si vede è la schermata del codice e non il velo di riservatezza:
    /// solo il blocco si apre con calma, il velo sparisce e basta (issue #27).
    private static var showsLock = false
    /// La finestra che sta uscendo: senza un riferimento suo, iOS la porta via subito e
    /// l'animazione non si vede.
    private static var leavingWindow: UIWindow?

    /// C'è una finestra davanti all'app (il codice, o il velo).
    static var isShowing: Bool { window != nil }

    static func show(_ content: some View, isLock: Bool = false) {
        guard let scene = windowScene else { return }
        showsLock = isLock

        // I dati servono anche qui: da «Ho dimenticato il codice» si cancella tutto.
        let root = content
            .modelContainer(DataController.shared.container)
            .appTextScale()
        #if DEBUG
        // Gli strumenti di test restano raggiungibili anche ad app bloccata.
        let hosted = AnyView(root.debugOverlay())
        #else
        let hosted = AnyView(root)
        #endif

        if let window, let host = window.rootViewController as? UIHostingController<AnyView> {
            host.rootView = hosted
            return
        }

        let host = UIHostingController(rootView: hosted)
        host.view.backgroundColor = .clear
        let new = UIWindow(windowScene: scene)
        new.windowLevel = .alert + 1
        new.rootViewController = host
        previousKey = scene.windows.first { $0.isKeyWindow }
        new.makeKeyAndVisible()
        window = new
    }

    /// Toglie la finestra. Sbloccando, il codice non sparisce di colpo: si allontana e si apre,
    /// e sotto arrivano i colori della giornata (issue #27).
    static func hide() {
        guard let leaving = window else { return }
        let opening = showsLock
        showsLock = false
        window = nil
        // La tastiera dell'app torna subito a essere quella che comanda, mentre il blocco esce.
        previousKey?.makeKeyAndVisible()
        previousKey = nil

        guard opening else {
            leaving.isHidden = true
            leaving.rootViewController = nil
            return
        }

        // Il riferimento va tenuto qui: lasciata a sé, iOS la smonta all'istante e
        // dell'animazione non si vede niente.
        leaving.isUserInteractionEnabled = false
        leavingWindow = leaving
        UIView.animate(withDuration: Self.openDuration, delay: 0, options: [.curveEaseInOut]) {
            leaving.alpha = 0
            leaving.transform = CGAffineTransform(scaleX: 1.06, y: 1.06)
        } completion: { _ in
            leaving.isHidden = true
            leaving.rootViewController = nil
            if leavingWindow === leaving { leavingWindow = nil }
        }
    }

    /// Quanto dura l'apertura. Lenta abbastanza da vedersi, corta abbastanza da non far
    /// aspettare chi vuole solo entrare.
    static let openDuration: TimeInterval = 0.62

    private static var windowScene: UIWindowScene? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        return scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
    }
}

/// Lo schermo coperto, per l'anteprima del selettore delle app.
private struct PrivacyCover: View {
    var body: some View {
        ZStack {
            AppColors.background.ignoresSafeArea()
            Image(systemName: "lock")
                .font(.system(size: 28, weight: .light))
                .foregroundStyle(AppColors.softText(0.3))
        }
    }
}
