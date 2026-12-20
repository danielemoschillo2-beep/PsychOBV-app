import SwiftUI

/// 10b — «Cosa è successo?». Si apre il giorno dopo un giorno saltato, prima del check-in
/// del mattino. Non chiede se l'obiettivo è stato fatto: quello l'app lo sa già.
///
/// Due momenti: prima le quattro risposte (nessuna delle quali è quella giusta), poi — solo
/// dopo aver risposto — lo scudo, se questa settimana c'è ancora. Lo scudo non si attiva mai
/// da solo. Senza scudo, «Continua».
///
/// «Preferisco non dirlo» offre lo scudo come le altre risposte, subito e senza la riga
/// facoltativa: non dire il motivo non deve costare più che dirlo (algoritmo.md, versione 1.0,
/// decisione 1).
///
/// Se la serie riparte da uno («Lascia perdere», o lo scudo non c'era) e c'erano foglie, le foglie
/// cadono davanti alla persona: la scena dello slancio perso (`LostMomentumView`, passo 3 di
/// `piano-1.0.md`), anche dopo «Preferisco non dirlo». Senza foglie non c'è niente da perdere: né
/// scena né riga, si va avanti.
struct MissedDayView: View {
    let pending: DayRollover.Pending
    /// Risposta scelta (nil = preferisce non dirlo), riga facoltativa, scudo sì/no, riga
    /// dettata sì/no. Salva la decisione; se le foglie devono cadere restituisce l'albero di prima
    /// e il record, e la scena arriva qui. Altrimenti `nil`, e la faccenda è chiusa.
    let onDone: (String?, String?, Bool, Bool) -> LostMomentum?
    /// Fine della scena dello slancio perso, «Vai avanti».
    var onSceneEnd: () -> Void = {}

    @Environment(\.colorScheme) private var colorScheme
    @State private var chosen: String?
    /// Ha toccato «Preferisco non dirlo» e c'è lo scudo da offrire.
    @State private var notSaying = false
    @State private var note = ""
    @FocusState private var isWriting: Bool
    @State private var dictation = DictationController()
    /// Almeno una parola della riga arriva dalla dettatura.
    @State private var usedDictation = false
    /// Lo slancio perso: le foglie che cadono, al posto di tutto il resto.
    @State private var lost: LostMomentum?

    var body: some View {
        if let lost {
            LostMomentumView(tree: lost.tree, record: lost.record, dayLabel: dayLabel, onDone: onSceneEnd)
                .transition(.opacity)
        } else {
            question
                .transition(.opacity)
        }
    }

    private var question: some View {
        ZStack {
            AppColors.backgroundAlt.ignoresSafeArea()

            CheckInBackground(mood: nil, dark: colorScheme == .dark, screen: .evening, variant: "saltato")

            VStack(alignment: .leading, spacing: 0) {
                Text(dayLabel)
                    .textCase(.uppercase)
                    .font(.app(11.5, weight: .medium))
                    .tracking(1.05)
                    .foregroundStyle(AppColors.smallText(0.42))
                    .padding(.top, 16)

                VStack(alignment: .leading, spacing: 12) {
                    Text(pending.missedDays.count > 1 ? "Cosa è successo in questi giorni?" : "Cosa è successo ieri?")
                        .font(.app(35, weight: .medium, relativeTo: .title))
                        .tracking(-1.3)
                        .foregroundStyle(AppColors.ink)
                        .fixedSize(horizontal: false, vertical: true)

                    Text("Non serve per giustificarti. Serve a me per chiederti meno, domani.")
                        .font(.app(18, relativeTo: .body))
                        .foregroundStyle(AppColors.secondaryText(0.58))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.top, 22)

                if notSaying {
                    afterNotSaying
                } else if chosen == nil {
                    answers
                } else {
                    afterAnswer
                }
            }
            .padding(.horizontal, AppSpacing.screenHorizontal)
            .padding(.bottom, 44)
        }
        .animation(.easeInOut(duration: 0.45), value: chosen)
        .animation(.easeInOut(duration: 0.45), value: notSaying)
        #if DEBUG
        // `-debugWords "parole"`: la riga già scritta, per provare le schermate senza tastiera.
        .onAppear {
            if note.isEmpty, let words = UserDefaults.standard.string(forKey: "debugWords") { note = words }
        }
        #endif
        .onDisappear { dictation.stop() }
    }

    // MARK: - Le quattro risposte

    private var answers: some View {
        VStack(spacing: 0) {
            VStack(spacing: 12) {
                ForEach(DayRollover.answers, id: \.self) { answer in
                    card(answer)
                }
            }
            .frame(maxHeight: .infinity)
            .padding(.vertical, 24)
            .riseIn()

            SecondaryTextButton(title: "Preferisco non dirlo") {
                if pending.canShield {
                    notSaying = true
                } else {
                    finish(nil, nil, usesShield: false, dictated: false)
                }
            }
        }
    }

    // MARK: - Dopo «Preferisco non dirlo»: solo lo scudo

    private var afterNotSaying: some View {
        VStack(alignment: .leading, spacing: 0) {
            Spacer(minLength: 24)
            shieldOffer
        }
        .riseIn()
    }

    // MARK: - Dopo la risposta: la riga facoltativa e lo scudo

    private var afterAnswer: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let chosen {
                Text(chosen)
                    .font(.app(21, relativeTo: .title3))
                    .foregroundStyle(AppColors.ink)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 19)
                    .padding(.horizontal, 24)
                    .background(
                        RoundedRectangle(cornerRadius: AppSpacing.cardRadius)
                            .fill(AppColors.surface(0.7))
                    )
                    .padding(.top, 24)
            }

            // Facoltativa davvero: non serve scrivere per tenere la serie. Si può anche dettare,
            // come in ogni punto in cui si scrive di sé (issue #32).
            VStack(alignment: .leading, spacing: 10) {
                ZStack(alignment: .topLeading) {
                    if note.isEmpty {
                        Text(dictation.state == .listening ? "Ti ascolto…" : "Se vuoi, aggiungi una riga")
                            .font(.app(18, relativeTo: .body))
                            .foregroundStyle(AppColors.softText(0.32))
                            .padding(.top, 8)
                            .padding(.leading, 5)
                            .allowsHitTesting(false)
                    }
                    TextEditor(text: $note)
                        .font(.app(18, relativeTo: .body))
                        .foregroundStyle(AppColors.secondaryText(0.8))
                        .scrollContentBackground(.hidden)
                        .focused($isWriting)
                }
                .frame(maxHeight: .infinity)
                // Come al mattino e la sera: solo sul telefono, e se non si può il microfono non c'è.
                .overlay(alignment: .bottomTrailing) {
                    if dictation.isAvailable {
                        DictationButton(
                            dictation: dictation,
                            text: $note,
                            onStart: { isWriting = false },
                            onDictated: { usedDictation = true }
                        )
                    }
                }

                DictationHint(state: dictation.state)
            }
            .padding(.top, 8)

            if pending.canShield {
                shieldOffer
            } else {
                noShield
            }
        }
        .riseIn()
    }

    private var shieldOffer: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Una volta a settimana un giorno saltato può non contare. Lo uso per ieri? I tuoi giorni di fila restano come sono.")
                .font(.app(18, relativeTo: .body))
                .foregroundStyle(AppColors.secondaryText(0.7))
                .fixedSize(horizontal: false, vertical: true)

            VStack(spacing: 4) {
                PrimaryButton(title: "Sì, usalo per ieri") {
                    dictation.stop()
                    isWriting = false
                    Haptics.soft()
                    finish(chosen, note, usesShield: true, dictated: usedDictation)
                }
                SecondaryTextButton(title: "No, lascia stare") {
                    dictation.stop()
                    isWriting = false
                    finish(chosen, note, usesShield: false, dictated: usedDictation)
                }
            }
        }
    }

    /// Senza scudo: la riga «La serie riparte da uno» non c'è più. Se c'erano foglie lo dice la
    /// scena dello slancio perso, e lì c'è anche il record; se non c'erano, non si è perso niente.
    private var noShield: some View {
        PrimaryButton(title: "Continua") {
            dictation.stop()
            isWriting = false
            Haptics.soft()
            finish(chosen, note, usesShield: false, dictated: usedDictation)
        }
    }

    /// Salva la decisione; se le foglie devono cadere, la scena prende il posto della domanda.
    private func finish(_ answer: String?, _ note: String?, usesShield: Bool, dictated: Bool) {
        guard let lost = onDone(answer, note, usesShield, dictated) else { return }
        withAnimation(.easeInOut(duration: 0.6)) { self.lost = lost }
    }

    // MARK: - Pezzi

    /// «Ieri» quando è uno solo; se sono di più si dice quanti, senza elencarli.
    private var dayLabel: String {
        if pending.missedDays.count > 1 {
            return "Sono passati \(pending.missedDays.count) giorni"
        }
        let calendar = Calendar.current
        let yesterday = calendar.date(byAdding: .day, value: -1, to: AppClock.shared.today)
        if let yesterday, calendar.isDate(pending.lastMissedDay, inSameDayAs: yesterday) { return "Ieri" }
        return Weekday.allCases.first {
            $0.calendarWeekday == calendar.component(.weekday, from: pending.lastMissedDay)
        }?.title ?? "Ieri"
    }

    private func card(_ answer: String) -> some View {
        let dark = colorScheme == .dark
        return Button {
            Haptics.soft()
            chosen = answer
        } label: {
            Text(answer)
                .font(.app(20, relativeTo: .title3))
                .foregroundStyle(AppColors.ink)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 19)
                .padding(.horizontal, 24)
                .background(
                    RoundedRectangle(cornerRadius: AppSpacing.cardRadius)
                        .fill(AppColors.surface(0.7))
                        .shadow(color: dark ? .black.opacity(0.45) : AppColors.ink.opacity(0.045), radius: 6, y: 1)
                )
        }
        .buttonStyle(SoftCardStyle())
    }
}

/// Carta tappabile: `translateY(-1px)` in 0.5s (design system).
struct SoftCardStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .offset(y: configuration.isPressed ? -1 : 0)
            .animation(.timingCurve(0.16, 0.84, 0.28, 1, duration: 0.5), value: configuration.isPressed)
    }
}
