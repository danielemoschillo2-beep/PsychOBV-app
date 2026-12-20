#if DEBUG
import SwiftUI

/// Pannello di test, Fase 9 passo 6: le 44 mattine della tabella approvata, rifatte dal motore da
/// solo. Per ognuna: se torna, cosa risponde e perché. Le parole esatte dell'obiettivo possono
/// essere diverse dalla tabella: si controllano risposta, grandezza, bilancia e tipo.
struct MorningEngineBenchView: View {
    @State private var results: [MorningEngineBench.Result] = []

    var body: some View {
        let table = results.filter { !MorningEngineBench.isRuleCase($0) }
        let rules = results.filter { MorningEngineBench.isRuleCase($0) }
        let content = PhraseContentBench.run()
        List {
            Section {
                ForEach(table, id: \.id) { entry($0) }
            } header: {
                Text("Mattine della tabella: \(table.filter(\.passed).count) su \(table.count) tornano")
            } footer: {
                Text("Le 44 mattine approvate, rifatte dal motore con gli storici del banco della memoria. Le parole dell'obiettivo possono cambiare: si controllano la risposta, la grandezza, il conto della bilancia e il tipo, quando la tabella lo decide per un motivo preciso.")
            }
            Section {
                ForEach(rules, id: \.id) { entry($0) }
            } header: {
                Text("Regole del motore: \(rules.filter(\.passed).count) su \(rules.count) tornano")
            } footer: {
                Text("Quello che la tabella non copre: una frase mostrata e non tenuta non torna per una settimana; quando torna, torna con altre parole.")
            }
            Section {
                ForEach(content.failures, id: \.text) { failure in
                    Text("\(failure.id) «\(failure.text)»: \(failure.words.joined(separator: ", "))")
                        .font(.caption).foregroundStyle(.red)
                }
            } header: {
                Text("Frasi senza cibo né spese: \(content.checked - content.failures.count) su \(content.checked)")
            } footer: {
                Text("Versione 1.0, decisione 5: nessuna frase parla di cibo o di spese. Le bevande restano.")
            }
        }
        .navigationTitle("Le mattine di prova")
        .navigationBarTitleDisplayMode(.inline)
        .task { results = MorningEngineBench.run() }
    }

    private func entry(_ result: MorningEngineBench.Result) -> some View {
        DisclosureGroup {
            ForEach(result.failures, id: \.self) { Text($0).font(.caption).foregroundStyle(.red) }
            ForEach(Array(MorningEngineBench.describe(result.decision).dropFirst().enumerated()), id: \.offset) { _, line in
                Text(line).font(.caption)
            }
            if result.id == "S10" {
                ForEach(result.rerolls, id: \.self) { Text("↻ " + $0).font(.caption) }
            }
        } label: {
            row(result)
        }
    }

    private func row(_ result: MorningEngineBench.Result) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: result.passed ? "checkmark.circle.fill" : "xmark.circle.fill")
                .foregroundStyle(result.passed ? .green : .red)
            VStack(alignment: .leading, spacing: 3) {
                Text("\(result.id) · \(result.title)").font(.caption.monospaced()).foregroundStyle(.secondary)
                Text("«\(result.text)»")
                Text(answer(result.decision)).font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private func answer(_ decision: MorningDecision) -> String {
        var text = decision.headline
        if let commitment = decision.commitment { text += ": " + commitment.name }
        if let goal = decision.goal { text += ": «\(goal.text)»" }
        if !decision.examples.isEmpty { text += ": " + decision.examples.map { "«\($0.text)»" }.joined(separator: " / ") }
        return text
    }
}
#endif
