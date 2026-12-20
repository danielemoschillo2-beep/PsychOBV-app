import Foundation
import CryptoKit
import LocalAuthentication
import Observation

/// Il blocco dell'app (Fase 8): un codice di 4 cifre **solo di questa app** (non quello
/// dell'iPhone: chi conosce il codice del telefono non deve entrare lo stesso), e Face ID o
/// Touch ID se la persona lo vuole. Spento finché non lo si accende dalle impostazioni.
///
/// - Si blocca all'apertura e quando l'app torna dallo sfondo dopo un po': quanto, lo sceglie la
///   persona nelle impostazioni (un minuto, all'inizio).
/// - Il codice non si salva mai: nel Keychain c'è solo la sua impronta (SHA-256 con sale),
///   leggibile solo da questo telefono e a telefono sbloccato.
/// - Dopo 5 codici sbagliati si aspetta un minuto, poi il doppio a ogni errore (al massimo
///   un'ora). Niente cancellazioni automatiche. Gli errori si contano anche nelle impostazioni
///   («Il codice di adesso»): lì, al quinto, l'app si chiude.
/// - **Le attese non guardano l'orologio del telefono** (10 novembre 2026): contano i secondi
///   dall'accensione, che dalle impostazioni non si spostano. Prima, portando indietro l'ora si
///   rientrava senza codice dopo essere usciti, e portandola avanti si saltava l'attesa.
/// - **Se il Keychain non risponde, il blocco resta chiuso**: prima un errore di lettura
///   all'avvio valeva come «nessun codice», e l'app si apriva.
/// - **Face ID vale finché è quello di quando l'hai acceso**: se sul telefono si aggiunge o si
///   cambia un volto o un'impronta, qui si spegne e serve il codice. Chi conosce il codice
///   dell'iPhone può aggiungere il suo volto, e non deve bastargli per entrare.
/// - Codice dimenticato: l'unico modo per rientrare è cancellare tutto e ricominciare. I dati
///   stanno solo sul telefono, e un recupero sarebbe una porta anche per chi non deve entrare.
/// - Le notifiche restano come sono: dicono solo la domanda del giorno.
@Observable
@MainActor
final class AppLock {
    static let shared = AppLock()

    static let codeLength = 4
    /// Codici sbagliati concessi prima di dover aspettare.
    static let freeAttempts = 5
    /// Fra quanto si può scegliere di riavere il codice, tornando nell'app (#25).
    static let relockChoices: [TimeInterval] = [0, 60, 5 * 60, 15 * 60]
    /// Quanto si aspetta all'inizio: un minuto, così uscire un attimo per leggere un messaggio
    /// non vuol dire riscrivere il codice.
    static let defaultRelockAfter: TimeInterval = 60

    /// Quanto si può restare fuori dall'app senza doverla sbloccare di nuovo.
    var relockAfter: TimeInterval {
        didSet {
            guard relockAfter != oldValue else { return }
            UserDefaults.standard.set(relockAfter, forKey: Keys.relock)
        }
    }

    private(set) var isEnabled: Bool
    private(set) var isLocked: Bool
    private(set) var usesBiometrics: Bool
    private(set) var failedAttempts: Int
    /// Quante volte l'app è stata aperta con il codice o con Face ID. Serve alle schermate sotto
    /// per accompagnare l'apertura con i colori, invece di comparire di colpo (issue #27).
    private(set) var openings = 0
    /// Fino a quando non si può riprovare, dopo troppi errori, secondo l'orologio del telefono.
    /// Serve solo alle schermate, per accorgersi che un'attesa è cominciata: il conto vero è
    /// `waitRemaining`, che l'orologio del telefono non lo guarda.
    private(set) var lockedOutUntil: Date?
    /// Face ID (o le impronte) è cambiato sul telefono da quando la persona l'ha acceso qui: si è
    /// spento da solo e la schermata di blocco lo dice, fino alla prossima apertura.
    private(set) var biometricsChanged = false

    /// Quando l'app è andata sullo sfondo, in secondi che non dipendono dall'orologio del telefono.
    private var backgroundedAt: ContinuousClock.Instant?
    /// L'attesa dopo troppi errori: quanto dura e quando è cominciata (`uptime`).
    private var waitSeconds: TimeInterval?
    private var waitStartedUptime: TimeInterval?
    /// All'avvio il Keychain non ha risposto: non si sa se un codice c'è. Nel dubbio il blocco
    /// resta chiuso, e si richiede appena si può (`recheckStore`).
    private var codeUnread = false

    nonisolated static let codeStoreService = "com.danielemoschillo.PsychOBV.lock"
    nonisolated static let codeStoreAccount = "code"
    /// Com'era Face ID sul telefono quando è stato acceso qui (un'impronta che dà iOS, non il volto).
    nonisolated static let biometryStoreAccount = "biometry"
    private let store = KeychainService(service: codeStoreService, account: codeStoreAccount)
    private let biometryStore = KeychainService(service: codeStoreService, account: biometryStoreAccount)

    private enum Keys {
        static let biometrics = "lock.biometrics"
        static let attempts = "lock.failedAttempts"
        static let lockedOut = "lock.lockedOutUntil"
        static let relock = "lock.relockAfter"
        static let waitSeconds = "lock.waitSeconds"
        static let waitStarted = "lock.waitStartedUptime"
    }

    private init() {
        let enabled: Bool
        do {
            enabled = try store.loadKey() != nil
        } catch {
            // Il Keychain non risponde (telefono appena acceso, o ancora bloccato): «non lo so»
            // non vuol dire «non c'è». Si resta chiusi finché non si riesce a leggere.
            enabled = true
            codeUnread = true
        }
        isEnabled = enabled
        isLocked = enabled
        #if DEBUG
        // `-debugUnlocked`: per le tavole di schermate si parte già dentro, solo per questo
        // avvio. Il codice resta acceso e al prossimo ritorno dallo sfondo si richiude.
        if ProcessInfo.processInfo.arguments.contains("-debugUnlocked") { isLocked = false }
        #endif
        usesBiometrics = enabled && UserDefaults.standard.bool(forKey: Keys.biometrics)
        failedAttempts = UserDefaults.standard.integer(forKey: Keys.attempts)
        lockedOutUntil = UserDefaults.standard.object(forKey: Keys.lockedOut) as? Date
        relockAfter = UserDefaults.standard.object(forKey: Keys.relock) as? TimeInterval
            ?? Self.defaultRelockAfter
        waitSeconds = UserDefaults.standard.object(forKey: Keys.waitSeconds) as? TimeInterval
        waitStartedUptime = UserDefaults.standard.object(forKey: Keys.waitStarted) as? TimeInterval

        if let waitSeconds, let started = waitStartedUptime {
            // I secondi dall'accensione sono tornati indietro: il telefono è stato riavviato.
            // L'attesa riparte da capo, così riavviare non serve a saltarla.
            if Self.uptime < started { startWait(waitSeconds) }
        } else if let until = lockedOutUntil {
            // Un'attesa cominciata con la versione di prima, che guardava l'orologio: riparte
            // da quello che mancava.
            startWait(min(max(until.timeIntervalSinceNow, 0), Self.longestWait))
        }
    }

    // MARK: - Accendere, spegnere, cambiare

    /// Accende il blocco con questo codice. Non blocca subito: si è appena scelto il codice.
    func enable(code: String) {
        guard save(code: code) else { return }
        isEnabled = true
        isLocked = false
        resetAttempts()
    }

    func change(code: String) {
        _ = save(code: code)
    }

    /// Spegne il blocco e dimentica il codice (anche da «Cancella tutto»), con tutto quello che
    /// era stato scelto intorno: Face ID e fra quanto richiederlo.
    func disable() {
        store.delete()
        isEnabled = false
        isLocked = false
        codeUnread = false
        setBiometrics(false)
        relockAfter = Self.defaultRelockAfter
        resetAttempts()
    }

    /// Accende o spegne Face ID. Accendendolo si ricorda com'è Face ID sul telefono in questo
    /// momento: se poi cambia, qui non vale più (`unlockWithBiometrics`).
    func setBiometrics(_ on: Bool) {
        usesBiometrics = on && isEnabled
        UserDefaults.standard.set(usesBiometrics, forKey: Keys.biometrics)
        biometricsChanged = false
        if usesBiometrics, let state = Self.biometryState() {
            try? biometryStore.saveKey(state)
        } else {
            biometryStore.delete()
        }
    }

    // MARK: - Sbloccare

    /// Controlla il codice. Se è giusto sblocca; se è sbagliato conta l'errore.
    /// Non si controlla niente mentre si è in attesa dopo troppi errori.
    @discardableResult
    func unlock(with code: String) -> Bool {
        recheckStore()
        guard isLocked, !isWaiting else { return false }
        switch check(code) {
        case .right:
            isLocked = false
            openings += 1
            biometricsChanged = false
            resetAttempts()
            return true
        case .wrong:
            registerMistake()
            return false
        case .unreadable:
            // Il Keychain non risponde: non è un errore della persona, non si conta.
            return false
        }
    }

    /// Controlla il codice senza sbloccare niente (impostazioni: prima di cambiarlo, toglierlo o
    /// accendere Face ID). Gli errori si contano come davanti alla porta: senza, chi ha in mano
    /// l'app aperta poteva provare tutti i diecimila codici da qui, senza attese. Al quinto
    /// errore l'app si chiude, e l'attesa si fa sulla schermata di blocco.
    func verify(_ code: String) -> Bool {
        guard !isWaiting else { return false }
        switch check(code) {
        case .right:
            resetAttempts()
            return true
        case .wrong:
            registerMistake()
            if isWaiting { isLocked = true }
            return false
        case .unreadable:
            return false
        }
    }

    /// Face ID o Touch ID. Il codice resta sempre possibile.
    func unlockWithBiometrics() async {
        recheckStore()
        guard isEnabled, usesBiometrics, isLocked, !isWaiting else { return }
        switch checkBiometry() {
        case .same:
            break
        case .changed:
            // Sul telefono Face ID non è più quello di quando è stato acceso qui: si spegne, e
            // per riaccenderlo servono il codice e le impostazioni.
            setBiometrics(false)
            biometricsChanged = true
            return
        case .unavailable:
            return
        }
        if await Self.authenticate(reason: "Per aprire PsychOBV") {
            isLocked = false
            openings += 1
            resetAttempts()
            // Acceso con una versione di prima, che non ricordava com'era Face ID: lo ricorda da qui.
            if ((try? biometryStore.loadKey()) ?? nil) == nil, let state = Self.biometryState() {
                try? biometryStore.saveKey(state)
            }
        }
    }

    /// Quanti secondi mancano prima di poter riprovare. Conta i secondi dall'accensione del
    /// telefono: cambiare data e ora dalle impostazioni non lo accorcia.
    var waitRemaining: TimeInterval {
        guard let waitSeconds, let started = waitStartedUptime else { return 0 }
        return max(waitSeconds - (Self.uptime - started), 0)
    }

    var isWaiting: Bool { waitRemaining > 0 }

    /// L'attesa più lunga dopo i codici sbagliati.
    private static let longestWait: TimeInterval = 3600

    /// I secondi dall'accensione del telefono, contati anche mentre dorme. Non sono l'ora: chi
    /// sposta data e ora dalle impostazioni non li tocca. Ripartono da zero solo riavviando.
    private static var uptime: TimeInterval {
        TimeInterval(clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW)) / 1_000_000_000
    }

    private func registerMistake() {
        failedAttempts += 1
        UserDefaults.standard.set(failedAttempts, forKey: Keys.attempts)
        if failedAttempts >= Self.freeAttempts {
            let extra = failedAttempts - Self.freeAttempts
            startWait(min(60 * pow(2, Double(extra)), Self.longestWait))
        }
    }

    private func startWait(_ seconds: TimeInterval) {
        waitSeconds = seconds
        waitStartedUptime = Self.uptime
        lockedOutUntil = Date.now.addingTimeInterval(seconds)
        UserDefaults.standard.set(seconds, forKey: Keys.waitSeconds)
        UserDefaults.standard.set(waitStartedUptime, forKey: Keys.waitStarted)
        UserDefaults.standard.set(lockedOutUntil, forKey: Keys.lockedOut)
    }

    /// Se all'avvio il Keychain non aveva risposto, si richiede: adesso si sa se un codice c'è.
    private func recheckStore() {
        guard codeUnread else { return }
        let stored: Data?
        do {
            stored = try store.loadKey()
        } catch {
            return
        }
        codeUnread = false
        if stored == nil {
            isEnabled = false
            isLocked = false
            usesBiometrics = false
        }
    }

    // MARK: - Sfondo

    func didEnterBackground() {
        backgroundedAt = .now
    }

    /// Tornando nell'app: si blocca solo se si è stati fuori più del tempo scelto.
    /// (Face ID fa passare l'app per «inattiva», non per lo sfondo: nessun ciclo.)
    func didBecomeActive() {
        defer { backgroundedAt = nil }
        recheckStore()
        guard isEnabled, let backgroundedAt else { return }
        // Non l'orologio del telefono: portandolo indietro mentre l'app era sullo sfondo, il
        // tempo passato veniva negativo e si rientrava senza codice.
        if ContinuousClock.now - backgroundedAt >= .seconds(relockAfter) {
            isLocked = true
        }
    }

    // MARK: - Face ID / Touch ID

    /// «Face ID», «Touch ID», oppure `nil` se il telefono non ne ha uno pronto da usare.
    static var biometryName: String? {
        let context = LAContext()
        guard context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil) else { return nil }
        switch context.biometryType {
        case .faceID: return "Face ID"
        case .touchID: return "Touch ID"
        case .opticID: return "Optic ID"
        default: return nil
        }
    }

    /// Chiede Face ID / Touch ID. Senza ripiego sul codice dell'iPhone: il codice che vale è
    /// quello dell'app.
    static func authenticate(reason: String) async -> Bool {
        let context = LAContext()
        context.localizedFallbackTitle = ""
        do {
            return try await context.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, localizedReason: reason)
        } catch {
            return false
        }
    }

    // MARK: - Impronta del codice

    private func save(code: String) -> Bool {
        var salt = Data(count: 16)
        let status = salt.withUnsafeMutableBytes { SecRandomCopyBytes(kSecRandomDefault, 16, $0.baseAddress!) }
        guard status == errSecSuccess else { return false }
        do {
            try store.saveKey(salt + Self.digest(code, salt: salt))
            return true
        } catch {
            return false
        }
    }

    private enum Check { case right, wrong, unreadable }

    private func check(_ code: String) -> Check {
        let stored: Data?
        do {
            stored = try store.loadKey()
        } catch {
            return .unreadable
        }
        guard let stored, stored.count > 16 else { return .wrong }
        let salt = stored.prefix(16)
        return Self.digest(code, salt: Data(salt)) == stored.dropFirst(16) ? .right : .wrong
    }

    private static func digest(_ code: String, salt: Data) -> Data {
        Data(SHA256.hash(data: salt + Data(code.utf8)))
    }

    private func resetAttempts() {
        failedAttempts = 0
        lockedOutUntil = nil
        waitSeconds = nil
        waitStartedUptime = nil
        UserDefaults.standard.removeObject(forKey: Keys.attempts)
        UserDefaults.standard.removeObject(forKey: Keys.lockedOut)
        UserDefaults.standard.removeObject(forKey: Keys.waitSeconds)
        UserDefaults.standard.removeObject(forKey: Keys.waitStarted)
    }

    #if DEBUG
    /// `-debugBiometryChanged YES`: fa finta che Face ID sul telefono sia cambiato da quando è
    /// stato acceso qui (nel simulatore togliere e rimettere il volto non cambia niente).
    func debugPretendBiometryChanged() {
        guard usesBiometrics else { return }
        try? biometryStore.saveKey(Data("un altro volto".utf8))
    }
    #endif

    // MARK: - Face ID è ancora quello?

    private enum BiometryCheck { case same, changed, unavailable }

    /// Com'è Face ID (o Touch ID) sul telefono adesso: un'impronta che cambia quando si aggiunge
    /// o si toglie un volto o un dito. `nil` se in questo momento non si può usare.
    private static func biometryState() -> Data? {
        let context = LAContext()
        guard context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil) else { return nil }
        return context.evaluatedPolicyDomainState
    }

    private func checkBiometry() -> BiometryCheck {
        let context = LAContext()
        guard context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil) else { return .unavailable }
        // Se iOS non dice com'è Face ID non c'è niente da confrontare: vale come prima di questo
        // controllo, e Face ID resta usabile.
        guard let now = context.evaluatedPolicyDomainState else { return .same }
        do {
            // Niente da confrontare: acceso con una versione di prima.
            guard let saved = try biometryStore.loadKey() else { return .same }
            return saved == now ? .same : .changed
        } catch {
            return .unavailable
        }
    }
}
