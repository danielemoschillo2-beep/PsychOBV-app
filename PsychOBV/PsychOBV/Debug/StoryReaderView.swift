#if DEBUG
import SwiftUI

/// Pannello di test, Fase 9 passo 4: si scrive un racconto e si vede cosa ha capito il
/// lettore, frase per frase e parola per parola, e cosa risponderebbe il motore (passo 6). Sotto,
/// il banco di prova: le mattine della tabella con quello che deve capire, e i racconti dell'altra
/// IA. Niente di quello che si scrive qui viene salvato.
struct StoryReaderView: View {
    @State private var text = ""
    @State private var useLemmas = true
    @State private var results: [StoryReaderBench.Result] = []
    @State private var others: [(id: String, reading: StoryReading)] = []
    @State private var showsOthers = false
    @FocusState private var isWriting: Bool

    private let lemmasAvailable = StoryLemmas.isAvailable

    init(initialText: String = "") {
        _text = State(initialValue: initialText)
    }

    var body: some View {
        let reading = StoryReader.read(text, useLemmas: useLemmas)
        ScrollViewReader { proxy in
            List {
                Section {
                    TextField("Scrivi un racconto del mattino…", text: $text, axis: .vertical)
                        .lineLimit(3...10)
                        .focused($isWriting)
                        .id("racconto")
                } footer: {
                    Text("Non si salva niente. Stesso testo, stessa lettura.")
                }

                if !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Section("Cosa ho capito") {
                        ForEach(reading.summary, id: \.self) { Text($0) }
                    }
                    MorningAnswerSection(reading: reading)
                    if !reading.hits.isEmpty {
                        Section("Parola per parola") {
                            ForEach(reading.hits) { hit in hitRow(hit, in: reading) }
                        }
                    }
                }

                Section {
                    Toggle("Usa la forma base di Apple", isOn: Binding(get: { useLemmas && lemmasAvailable },
                                                                      set: { useLemmas = $0 }))
                        .disabled(!lemmasAvailable)
                } footer: {
                    Text(lemmasAvailable
                         ? "Su questo telefono c'è: aiuta con le parole che il dizionario non riconosce da solo, senza cambiare le altre."
                         : "Su questo telefono non c'è (nel simulatore non arriva mai). Si chiede ad Apple da «Prova degli strumenti della lingua».")
                }

                Section {
                    ForEach(results, id: \.id) { result in
                        Button {
                            text = result.text
                            proxy.scrollTo("racconto", anchor: .top)
                        } label: {
                            benchRow(result)
                        }
                        .buttonStyle(.plain)
                    }
                } header: {
                    Text("Mattine di prova: \(results.filter(\.passed).count) su \(results.count) tornano")
                } footer: {
                    Text("Le 24 mattine della tabella approvata, più i casi delle regole del lettore. Tocca un racconto per leggerlo sopra.")
                }

                Section {
                    DisclosureGroup("Mostra i racconti", isExpanded: $showsOthers) {
                        ForEach(others, id: \.id) { other in
                            Button {
                                text = other.reading.text
                                proxy.scrollTo("racconto", anchor: .top)
                            } label: {
                                otherRow(id: other.id, reading: other.reading)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                } header: {
                    Text("Racconti dell'altra IA: \(understoodOthers) su \(others.count) con qualcosa di riconosciuto")
                } footer: {
                    Text("Scritti da un'altra IA su richiesta di Daniele, con gli errori di battitura di chi scrive dal telefono. Senza risposte attese: dicono dove mancano parole.")
                }
            }
            .scrollDismissesKeyboard(.immediately)
            .toolbar {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Fine") { isWriting = false }
                }
            }
        }
        .navigationTitle("Cosa ho capito")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: useLemmas) {
            results = StoryReaderBench.run(useLemmas: useLemmas)
            others = StoryReaderBench.readOthers(useLemmas: useLemmas)
        }
    }

    private var understoodOthers: Int {
        others.filter { !$0.reading.summary.isEmpty && Self.recognizesSomething($0.reading) }.count
    }

    private static func recognizesSomething(_ reading: StoryReading) -> Bool {
        reading.hits.contains { !["vago", "negazione", "tempo", StoryReader.idiomCategory].contains($0.category) }
    }

    private func hitRow(_ hit: StoryHit, in reading: StoryReading) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("«\(hit.words)»")
            Text(details(of: hit, in: reading))
                .font(.caption)
                .foregroundStyle(reading.counts(hit) ? .secondary : Color.orange)
        }
    }

    private func details(of hit: StoryHit, in reading: StoryReading) -> String {
        var parts = [reading.categoryName(hit.category) + (hit.isVerb ? ", verbo" : "")]
        if ItalianStemmer.normalize(hit.entry) != ItalianStemmer.normalize(hit.words) { parts.append("voce «\(hit.entry)»") }
        if hit.time != .today { parts.append(hit.time.title) }
        // «Al passato» solo quando è il motivo per cui non conta: «ho avuto la riunione».
        if hit.pastTense, hit.time == .today, !hit.negated, !reading.counts(hit) { parts.append("al passato") }
        if hit.negated { parts.append("negata") }
        if hit.viaLemma { parts.append("con la forma base di Apple") }
        return parts.joined(separator: " · ")
    }

    private func benchRow(_ result: StoryReaderBench.Result) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: result.passed ? "checkmark.circle.fill" : "xmark.circle.fill")
                .foregroundStyle(result.passed ? .green : .red)
            VStack(alignment: .leading, spacing: 3) {
                Text(result.id).font(.caption.monospaced()).foregroundStyle(.secondary)
                Text(result.text)
                ForEach(result.failures, id: \.self) { failure in
                    Text(failure).font(.caption).foregroundStyle(.red)
                }
            }
        }
    }

    private func otherRow(id: String, reading: StoryReading) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(id).font(.caption.monospaced()).foregroundStyle(.secondary)
            Text(reading.text)
            Text(Self.recognizesSomething(reading)
                 ? reading.summary.dropLast(reading.summary.last?.hasPrefix("Non conta") == true ? 1 : 0).joined(separator: "\n")
                 : "Non riconosco niente")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}
#endif
