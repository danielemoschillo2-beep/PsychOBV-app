#if DEBUG
import SwiftData
import SwiftUI

/// «Cosa risponderei» (Fase 9, passo 6), dentro «Cosa ho capito»: la risposta del motore al
/// racconto scritto lì sopra, con lo storico di questo telefono (o della persona finta generata
/// dal pannello), il cursore e l'ora scelti qui. Non si salva niente.
struct MorningAnswerSection: View {
    let reading: StoryReading

    enum TryMood: String, CaseIterable, Identifiable {
        case skipped, good, neutral, heavy, full

        var id: Self { self }

        var title: String {
            switch self {
            case .skipped: "Saltato"
            case .good: "Bene"
            case .neutral: "Né su né giù"
            case .heavy: "Pesante"
            case .full: "Piena, troppo"
            }
        }

        var color: MoodColor? {
            switch self {
            case .skipped: nil
            case .good: .leggero
            case .neutral: .nonSaprei
            case .heavy: .pesante
            case .full: .pieno
            }
        }

        var valence: Double? {
            switch self {
            case .good: 0.8
            case .neutral: 0.5
            case .heavy: 0.2
            case .skipped, .full: nil
            }
        }
    }

    @Environment(\.modelContext) private var modelContext
    @Query private var users: [User]
    @State private var memory: MemoryReading?
    @State private var mood: TryMood = .neutral
    @State private var time = AppClock.shared.now
    /// Le frasi date da «Dammene un altro», dopo la prima.
    @State private var rerolls: [MorningEngine.Proposal] = []
    /// Dopo due cambi: la 3d.
    @State private var asked: [MorningEngine.Proposal]?

    var body: some View {
        Section {
            Picker("Cursore", selection: $mood) {
                ForEach(TryMood.allCases) { Text($0.title).tag($0) }
            }
            DatePicker("Ora del check-in", selection: $time, displayedComponents: .hourAndMinute)
            if let memory {
                let today = today()
                let decision = MorningEngine.decide(today, memory: memory)
                // «Preferisco un altro obiettivo» al posto dell'impegno (passo 8).
                let instead = decision.response == .commitment
                    ? MorningEngine.decide(today, memory: memory, commitmentDeclined: true) : nil
                answer(decision, instead: instead)
                if decision.response == .appWrites, decision.goal != nil, asked == nil {
                    Button("Dammene un altro") { another(today, memory: memory, decision: decision) }
                }
                Text(reasons(decision, instead: instead).joined(separator: "\n"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        } header: {
            Text("Cosa risponderei")
        } footer: {
            Text(users.isEmpty
                 ? "Nessun profilo: rispondo come al primo giorno. Non si salva niente."
                 : "Con lo storico di questo telefono, o della persona finta generata dal pannello. Il giorno libero non c'entra: lo decide il calendario. Non si salva niente.")
        }
        .task { memory = loadMemory() }
        .onChange(of: reading.text) { resetRerolls() }
        .onChange(of: mood) { resetRerolls() }
        .onChange(of: time) { resetRerolls() }
    }

    @ViewBuilder
    private func answer(_ decision: MorningDecision, instead: MorningDecision?) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(decision.headline).font(.headline)
            if let commitment = decision.commitment {
                Text("Oggi l'obiettivo ce l'hai già: \(commitment.name). Basta quello.")
            }
            if decision.response == .grave { Text("«Mi dispiace.» Due strade alla pari: «Per oggi niente» o «Una cosa piccola».") }
            if decision.response == .fullDay { Text("«Oggi non ti chiedo niente.»") }
            if decision.response == .pauseProposal { Text("«Sono giorni pesanti. Vuoi prenderti oggi?»") }
            if decision.response == .support { Text("Niente obiettivo: il messaggio di supporto, con Parliamone a un tocco.") }
            if let goal = decision.goal {
                let label = decision.response == .fullDay ? "Se chiede comunque un obiettivo" : decision.response == .grave ? "«Una cosa piccola»" : nil
                phrase(goal, label: label, crossed: !rerolls.isEmpty || asked != nil)
            }
            ForEach(Array(rerolls.enumerated()), id: \.offset) { index, proposal in
                phrase(proposal, label: "Dammene un altro", crossed: index < rerolls.count - 1 || asked != nil)
            }
            ForEach(Array((asked ?? decision.examples).enumerated()), id: \.offset) { _, example in
                phrase(example, label: asked == nil ? "Esempio" : "Dopo due cambi, chiede. Esempio", crossed: false)
            }
            if let declined = decision.ifDeclined {
                Text("Se dice no: \(declined.headline)").font(.subheadline)
                if let goal = declined.goal { phrase(goal, label: nil, crossed: false) }
            }
            if let instead {
                Text("Se preferisce un altro obiettivo: \(instead.headline)").font(.subheadline)
                if let goal = instead.goal { phrase(goal, label: nil, crossed: false) }
                ForEach(Array(instead.examples.enumerated()), id: \.offset) { _, example in
                    phrase(example, label: "Esempio", crossed: false)
                }
            }
        }
        .padding(.vertical, 2)
    }

    private func phrase(_ proposal: MorningEngine.Proposal, label: String?, crossed: Bool) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            if let label { Text(label).font(.caption).foregroundStyle(.secondary) }
            Text("«\(proposal.text)»").strikethrough(crossed)
            Text("\(GoalPhrases.shared.typeName(proposal.phrase.type)) · \(proposal.phrase.minutes) minuti")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    /// Il perché della risposta, poi quello di ogni frase proposta.
    private func reasons(_ decision: MorningDecision, instead: MorningDecision?) -> [String] {
        var lines = decision.allReasons
        if let declined = decision.ifDeclined { lines += ["Se dice no alla pausa:"] + declined.allReasons }
        if let instead { lines += ["Se preferisce un altro obiettivo:"] + instead.allReasons }
        lines += rerolls.flatMap(\.why)
        if let asked { lines += asked.flatMap(\.why) }
        return lines
    }

    private func another(_ today: MorningEngine.Today, memory: MemoryReading, decision: MorningDecision) {
        let seen = ([decision.goal].compactMap { $0 } + rerolls).map(\.phrase)
        switch MorningEngine.another(today, memory: memory, decision: decision, proposed: seen) {
        case .goal(let next): rerolls.append(next)
        case .ask(let examples, _): asked = examples
        }
    }

    private func resetRerolls() {
        rerolls = []
        asked = nil
    }

    private func today() -> MorningEngine.Today {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: time)
        return MorningEngine.Today(reading: reading, mood: mood.color, valence: mood.valence, date: AppClock.shared.today,
                                   hour: parts.hour ?? 8, minute: parts.minute ?? 0, seed: users.first?.id.uuidString ?? "")
    }

    private func loadMemory() -> MemoryReading {
        if let user = users.first { return MorningMemory.read(user: user, context: modelContext) }
        let today = AppClock.shared.today
        return MorningMemory.read(days: [], profile: .init(creationDate: today, motivation: nil, freeTime: nil, pauseWeekday: nil),
                                  today: today)
    }
}
#endif
