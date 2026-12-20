#if DEBUG
import SwiftUI

/// Pannello di test, Fase 10: la rete di sicurezza. In alto si prova una frase qualunque; sotto,
/// il banco di prova (`SafetyBench`): le frasi nei tre gruppi e le quattro schermate.
struct SafetyBenchView: View {
    @State private var text = ""
    @State private var phrases: [SafetyBench.PhraseResult] = []
    @State private var flows: [SafetyBench.FlowResult] = []

    var body: some View {
        List {
            Section {
                TextField("Scrivi una frase", text: $text, axis: .vertical)
                if !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    trial
                }
            } header: {
                Text("Prova una frase")
            } footer: {
                Text("Lo stesso controllo del racconto del mattino, delle parole della sera, dei pensieri del momento e della riga del giorno saltato. Le liste sono provvisorie: quelle vere si fanno con la psicologa.")
            }

            ForEach(SafetyBench.Group.allCases, id: \.self) { group in
                let inGroup = phrases.filter { $0.testCase.group == group }
                Section {
                    ForEach(inGroup, id: \.id) { row($0) }
                } header: {
                    Text("\(group.title): \(inGroup.filter(\.passed).count) su \(inGroup.count)")
                } footer: {
                    if group == .inDoubt {
                        Text("Falsi allarmi accettati: le negazioni non spengono niente, e nel dubbio il supporto si mostra.")
                    }
                }
            }

            Section {
                ForEach(flows, id: \.title) { flow in
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        mark(flow.passed)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(flow.title)
                            ForEach(flow.failures, id: \.self) { Text($0).font(.caption).foregroundStyle(.red) }
                            ForEach(flow.lines, id: \.self) { Text($0).font(.caption).foregroundStyle(.secondary) }
                        }
                    }
                }
            } header: {
                Text(flows.isEmpty ? "Le schermate: in corso…" : "Le schermate: \(flows.filter(\.passed).count) su \(flows.count)")
            } footer: {
                Text("Il mattino, il giorno saltato, la sera e un pensiero del momento, fatti passare dal check-in vero su una persona finta in memoria. Non tocca i dati di questo telefono.")
            }
        }
        .navigationTitle("La rete di sicurezza")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            phrases = SafetyBench.runPhrases()
            flows = await SafetyBench.runFlows()
        }
    }

    private var trial: some View {
        let alarms = SafetyCheck.alarms(in: text)
        let harmless = StoryReader.read(text).hits.filter { $0.category == StoryReader.notRiskCategory }
        return VStack(alignment: .leading, spacing: 4) {
            Text(alarms.isEmpty ? "Il supporto non compare" : "Il supporto compare")
                .font(.headline)
                .foregroundStyle(alarms.isEmpty ? Color.secondary : Color.red)
            if !alarms.isEmpty {
                Text("Per: " + alarms.map { "«\($0.words)»" }.joined(separator: ", ")).font(.caption)
            }
            if !harmless.isEmpty {
                Text("Non è rischio: " + harmless.map { "«\($0.words)»" }.joined(separator: ", ")).font(.caption)
            }
        }
    }

    private func row(_ result: SafetyBench.PhraseResult) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            mark(result.passed)
            VStack(alignment: .leading, spacing: 3) {
                Text(result.id).font(.caption.monospaced()).foregroundStyle(.secondary)
                Text("«\(result.testCase.text)»")
                if !result.alarms.isEmpty {
                    Text("Scatta per: " + result.alarms.map { "«\($0)»" }.joined(separator: ", "))
                        .font(.caption).foregroundStyle(.secondary)
                }
                if !result.harmless.isEmpty {
                    Text("Non è rischio: " + result.harmless.map { "«\($0)»" }.joined(separator: ", "))
                        .font(.caption).foregroundStyle(.secondary)
                }
                if let note = result.testCase.note {
                    Text(note).font(.caption).italic().foregroundStyle(.secondary)
                }
            }
        }
    }

    private func mark(_ passed: Bool) -> some View {
        Image(systemName: passed ? "checkmark.circle.fill" : "xmark.circle.fill")
            .foregroundStyle(passed ? .green : .red)
    }
}
#endif
