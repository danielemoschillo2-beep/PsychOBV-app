import SwiftUI

/// «Blocco dell'app» nelle impostazioni: accenderlo (scegli il codice, riscrivilo, poi Face ID
/// se c'è), cambiarlo, toglierlo. Per cambiarlo o toglierlo serve il codice di adesso: l'app
/// aperta in mano a qualcun altro non basta a spegnerlo.
///
/// Alla fine c'è una schermata che dice com'è andata e cosa succede da adesso: prima si tornava
/// alla pagina di prima e non era chiaro che fosse finito (issue #25). Da lì, o dalla pagina
/// principale si sceglie anche **fra quanto** richiedere il codice tornando nell'app.
///
/// Schermata **non presente nel design consegnato**: stesso impianto di 8b, copy di test.
struct AppLockSettingView: View {
    let onDone: () -> Void

    private var lock: AppLock { .shared }

    private enum Step: Equatable {
        case overview
        case newCode
        case confirmCode(first: String)
        case currentCode(then: Purpose)
        case offerBiometrics
        case relockTime
        case done(Outcome)
    }

    private enum Purpose: Equatable { case change, disable, biometrics }

    /// Cos'è appena successo, per la schermata di fine.
    private enum Outcome: Equatable { case enabled, changed }

    @State private var step: Step = .overview
    @State private var mistakes = 0
    @State private var note: String?
    /// Il tempo che si sta scegliendo: «←» lo butta, «Va bene» lo tiene.
    @State private var relockDraft: TimeInterval = AppLock.defaultRelockAfter
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// Col testo grande il valore va sotto al nome invece che accanto.
    private var layout: AnyLayout {
        dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
            : AnyLayout(HStackLayout(spacing: 16))
    }

    private var biometryName: String? { AppLock.biometryName }

    var body: some View {
        Group {
            switch step {
            case .overview:
                overview
            case .newCode:
                codePage(title: lock.isEnabled ? "Scegli il codice nuovo" : "Scegli un codice",
                         subtitle: "Quattro cifre, solo di questa app. Non usare quello dell'iPhone.") { code in
                    note = nil
                    step = .confirmCode(first: code)
                }
            case .confirmCode(let first):
                codePage(title: "Scrivilo di nuovo", subtitle: "Per essere sicuri.") { code in
                    guard code == first else {
                        mistakes += 1
                        note = "Non erano uguali. Riprova da capo."
                        step = .newCode
                        return
                    }
                    if lock.isEnabled {
                        lock.change(code: code)
                        finish(.changed)
                    } else {
                        lock.enable(code: code)
                        if biometryName != nil {
                            step = .offerBiometrics
                        } else {
                            finish(.enabled)
                        }
                    }
                }
            case .currentCode(let purpose):
                codePage(title: "Il codice di adesso", subtitle: Self.subtitle(for: purpose)) { code in
                    guard lock.verify(code) else {
                        mistakes += 1
                        note = "Codice sbagliato."
                        return
                    }
                    note = nil
                    switch purpose {
                    case .change:
                        step = .newCode
                    case .disable:
                        lock.disable()
                        Haptics.soft()
                        note = "Il blocco è spento."
                        step = .overview
                    case .biometrics:
                        step = .overview
                        Task {
                            if await AppLock.authenticate(reason: "Per aprire PsychOBV senza codice") {
                                lock.setBiometrics(true)
                            }
                        }
                    }
                }
            case .offerBiometrics:
                offerBiometrics
            case .relockTime:
                relockPage
            case .done(let outcome):
                donePage(outcome)
            }
        }
        .transition(.opacity)
        .animation(.easeInOut(duration: 0.3), value: step)
    }

    // MARK: - Pagina principale

    private var overview: some View {
        SettingsPage(
            label: "Blocco dell'app",
            title: lock.isEnabled ? "Il blocco è acceso." : "Tieni l'app per te.",
            note: note,
            primaryTitle: lock.isEnabled ? "Cambia codice" : "Scegli un codice",
            onBack: onDone,
            onPrimary: {
                Haptics.soft()
                note = nil
                step = lock.isEnabled ? .currentCode(then: .change) : .newCode
            },
            secondaryTitle: lock.isEnabled ? "Togli il blocco" : nil,
            onSecondary: {
                note = nil
                step = .currentCode(then: .disable)
            }
        ) {
            VStack(alignment: .leading, spacing: 18) {
                paragraph("Un codice di 4 cifre, solo di questa app: non è quello dell'iPhone.")
                paragraph("Te lo chiedo quando apri l'app, e \(Self.relockSentence(lock.relockAfter)).")
                paragraph("Le notifiche restano come sono: dicono solo la domanda del giorno, niente di tuo.")
                paragraph("Se dimentichi il codice, l'unico modo per rientrare è cancellare tutto e ricominciare.")

                if lock.isEnabled {
                    VStack(spacing: 0) {
                        settingRow("Richiedilo", value: Self.relockLabel(lock.relockAfter)) {
                            note = nil
                            relockDraft = lock.relockAfter
                            step = .relockTime
                        }
                        if let biometryName {
                            settingRow(biometryName, value: lock.usesBiometrics ? "Sì" : "No",
                                       action: toggleBiometrics)
                        }
                    }
                    .padding(.top, 8)
                }
            }
            .padding(.top, 28)
            .frame(maxHeight: .infinity, alignment: .top)
        }
    }

    // MARK: - Fra quanto richiederlo (#25)

    private var relockPage: some View {
        SettingsPage(
            label: "Blocco dell'app",
            title: "Fra quanto te lo richiedo?",
            note: "Vale quando torni nell'app dopo essere uscito. Quando la apri da chiusa, te lo chiedo sempre.",
            onBack: { step = .overview },
            onPrimary: {
                Haptics.soft()
                lock.relockAfter = relockDraft
                step = .overview
            }
        ) {
            VStack(spacing: 0) {
                ForEach(AppLock.relockChoices, id: \.self) { seconds in
                    Button {
                        Haptics.soft()
                        relockDraft = seconds
                    } label: {
                        HStack {
                            Text(Self.relockLabel(seconds))
                                .font(.app(19))
                                .foregroundStyle(AppColors.ink)
                            Spacer()
                            Circle()
                                .fill(AppColors.ink.opacity(relockDraft == seconds ? 0.75 : 0))
                                .frame(width: 9, height: 9)
                        }
                        .padding(.vertical, 19)
                        .padding(.horizontal, 2)
                        .contentShape(Rectangle())
                        .overlay(alignment: .bottom) {
                            if seconds != AppLock.relockChoices.last {
                                Rectangle().fill(AppColors.ink.opacity(0.08)).frame(height: 1)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(relockDraft == seconds ? .isSelected : [])
                }
            }
            .padding(.top, 24)
            .frame(maxHeight: .infinity, alignment: .top)
        }
    }

    // MARK: - Fine (#25)

    /// Dice com'è andata e cosa succede da adesso: senza questa, finito il codice si tornava alla
    /// pagina di prima e non era chiaro che ci fosse altro da fare (o niente).
    private func donePage(_ outcome: Outcome) -> some View {
        SettingsPage(
            label: "Blocco dell'app",
            title: outcome == .enabled ? "Fatto, il blocco è acceso." : "Fatto, il codice è cambiato.",
            onBack: onDone,
            onPrimary: {
                Haptics.soft()
                onDone()
            }
        ) {
            VStack(alignment: .leading, spacing: 18) {
                paragraph("Te lo chiedo quando apri l'app, e \(Self.relockSentence(lock.relockAfter)).")
                if lock.usesBiometrics, let biometryName {
                    paragraph("Oppure \(biometryName), se ti riconosce.")
                }
                if outcome == .enabled {
                    paragraph("Se lo dimentichi, l'unico modo per rientrare è cancellare tutto: tienilo a mente.")
                }
            }
            .padding(.top, 28)
            .frame(maxHeight: .infinity, alignment: .top)
        }
    }

    // MARK: - Altre pagine

    private var offerBiometrics: some View {
        SettingsPage(
            label: "Blocco dell'app",
            title: "Vuoi usare anche \(biometryName ?? "Face ID")?",
            note: "Il codice resta sempre, se \(biometryName ?? "Face ID") non ti riconosce.",
            primaryTitle: "Sì, usa \(biometryName ?? "Face ID")",
            onBack: { finish(.enabled) },
            onPrimary: {
                Task {
                    // La prima volta iOS chiede il permesso: si accende solo se va a buon fine.
                    if await AppLock.authenticate(reason: "Per aprire PsychOBV senza codice") {
                        lock.setBiometrics(true)
                    }
                    finish(.enabled)
                }
            },
            secondaryTitle: "Solo il codice",
            onSecondary: { finish(.enabled) }
        ) {
            Color.clear
        }
    }

    private func codePage(title: String, subtitle: String, onComplete: @escaping (String) -> Void) -> some View {
        SettingsPage(
            label: "Blocco dell'app",
            title: title,
            onBack: {
                note = nil
                step = .overview
            }
        ) {
            VStack(spacing: 28) {
                VStack(spacing: 6) {
                    Text(subtitle)
                        .font(.app(16, relativeTo: .subheadline))
                        .foregroundStyle(AppColors.smallText(0.55))
                    Text(note ?? " ")
                        .font(.app(15))
                        .foregroundStyle(AppColors.secondaryText(0.7))
                }
                .multilineTextAlignment(.center)

                PinPad(mistakes: mistakes, onComplete: onComplete)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 20)
            .frame(maxHeight: .infinity, alignment: .top)
        }
    }

    // MARK: - Azioni

    /// Spegnerlo è libero. Per accenderlo serve prima il codice dell'app: chi ha in mano l'app
    /// aperta e ha il suo volto sul telefono non deve potersi aprire la porta da solo.
    private func toggleBiometrics() {
        if lock.usesBiometrics {
            lock.setBiometrics(false)
            return
        }
        note = nil
        step = .currentCode(then: .biometrics)
    }

    private static func subtitle(for purpose: Purpose) -> String {
        switch purpose {
        case .change: "Prima di sceglierne uno nuovo."
        case .disable: "Per togliere il blocco."
        case .biometrics: "Per accendere \(AppLock.biometryName ?? "Face ID")."
        }
    }

    private func finish(_ outcome: Outcome) {
        Haptics.soft()
        note = nil
        step = .done(outcome)
    }

    // MARK: - Parole e pezzi

    /// «Subito», «Dopo un minuto», «Dopo 5 minuti»…
    private static func relockLabel(_ seconds: TimeInterval) -> String {
        switch seconds {
        case 0: return "Subito"
        case 60: return "Dopo un minuto"
        default: return "Dopo \(Int(seconds / 60)) minuti"
        }
    }

    /// Come si dice in una frase: «…e quando ci torni dopo più di un minuto».
    private static func relockSentence(_ seconds: TimeInterval) -> String {
        switch seconds {
        case 0: return "ogni volta che ci torni"
        case 60: return "quando ci torni dopo più di un minuto"
        default: return "quando ci torni dopo più di \(Int(seconds / 60)) minuti"
        }
    }

    private func settingRow(_ title: String, value: String, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.soft()
            action()
        } label: {
            layout {
                Text(title)
                    .font(.app(19))
                    .foregroundStyle(AppColors.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(value)
                    .font(.app(19))
                    .foregroundStyle(AppColors.secondaryText(0.5))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.vertical, 19)
            .padding(.horizontal, 2)
            .contentShape(Rectangle())
            .overlay(alignment: .top) {
                Rectangle().fill(AppColors.ink.opacity(0.08)).frame(height: 1)
            }
        }
        .buttonStyle(.plain)
    }

    private func paragraph(_ text: String) -> some View {
        Text(text)
            .font(.app(18, relativeTo: .body))
            .foregroundStyle(AppColors.secondaryText(0.72))
            .fixedSize(horizontal: false, vertical: true)
    }
}
