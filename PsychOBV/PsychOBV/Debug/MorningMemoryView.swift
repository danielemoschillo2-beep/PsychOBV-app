#if DEBUG
import SwiftUI
import SwiftData

/// Pannello di test, Fase 9 passo 5: cosa ricorda il motore delle ultime due settimane.
/// Legge i dati di questo telefono (o della persona finta generata dal pannello). Sotto, il
/// banco di prova: gli storici della tabella approvata, che devono dare gli stessi conti.
struct MorningMemoryView: View {
    @Environment(\.modelContext) private var modelContext
    @Query private var users: [User]
    @State private var results: [MorningMemoryBench.Result] = []

    private static let italian = Locale(identifier: "it_IT")
    private static let dayStyle = Date.FormatStyle.dateTime.weekday(.abbreviated).day().month(.abbreviated).locale(italian)

    var body: some View {
        let reading = users.first.map { MorningMemory.read(user: $0, context: modelContext) }
        List {
            if let reading {
                Section {
                    ForEach(reading.summary, id: \.self) { Text($0) }
                } header: {
                    Text("Cosa ricordo")
                } footer: {
                    Text("Dai dati di questo telefono. Per provare altri storici, genera una persona finta dalla sezione «Persona» del pannello e torna qui.")
                }
                Section("Giorno per giorno") {
                    ForEach(reading.days) { dayRow($0) }
                }
            } else {
                Section {
                    Text("Nessun profilo: fai l'onboarding o genera una persona finta.")
                }
            }

            Section {
                ForEach(results, id: \.id) { result in
                    DisclosureGroup {
                        ForEach(result.failures, id: \.self) { Text($0).font(.caption).foregroundStyle(.red) }
                        ForEach(result.reading.summary, id: \.self) { Text($0).font(.caption) }
                    } label: {
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            Image(systemName: result.passed ? "checkmark.circle.fill" : "xmark.circle.fill")
                                .foregroundStyle(result.passed ? .green : .red)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(result.id).font(.caption.monospaced()).foregroundStyle(.secondary)
                                Text(result.title)
                            }
                        }
                    }
                }
            } header: {
                Text("Storici della tabella: \(results.filter(\.passed).count) su \(results.count) tornano")
            } footer: {
                Text("Gli storici della tabella delle mattine di prova, rifatti giorno per giorno. Aprili per vedere cosa ricorda.")
            }
        }
        .navigationTitle("Cosa ricordo")
        .navigationBarTitleDisplayMode(.inline)
        .task { results = MorningMemoryBench.run() }
    }

    private func dayRow(_ day: MemoryReading.DayLine) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(day.date.formatted(Self.dayStyle))
            Text(details(of: day))
                .font(.caption)
                .foregroundStyle(day.tiring ? .orange : .secondary)
        }
    }

    private func details(of day: MemoryReading.DayLine) -> String {
        guard day.answered else { return "nessuna risposta" }
        var parts: [String] = []
        if let value = day.value { parts.append("umore " + MoodScale.band(for: value).title.lowercased()) }
        if day.morningColor == .pieno { parts.append("mattina piena, troppo") }
        if let evening = day.eveningColor { parts.append("sera " + Self.word(for: evening)) }
        if let why = day.tiringWhy { parts.append("faticoso: " + why) }
        if let goal = day.goal {
            switch goal.mode {
            case .pause: parts.append("giorno libero")
            case .accommodation: parts.append("giornata piena")
            default:
                var text = goal.source?.title ?? "obiettivo"
                if goal.rerolls > 0 { text += ", cambiato \(goal.rerolls) \(goal.rerolls == 1 ? "volta" : "volte")" }
                parts.append(text + (goal.completed ? ", fatto" : ", non fatto"))
            }
        }
        return parts.joined(separator: " · ")
    }

    private static func word(for color: MoodColor) -> String {
        switch color {
        case .leggero: "leggera"
        case .pesante: "pesante"
        case .pieno: "piena, troppo"
        case .nonSaprei: "né su né giù"
        }
    }
}
#endif
