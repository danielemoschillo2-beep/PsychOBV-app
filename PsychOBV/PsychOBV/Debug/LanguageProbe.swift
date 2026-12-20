#if DEBUG
import Foundation
import NaturalLanguage
import SwiftUI
import UIKit

/// Fase 9, passo 2: cosa sa fare questo telefono con l'italiano **senza rete**. Serve a
/// decidere come leggere il racconto: con la forma base delle parole e la vicinanza di
/// significato di Apple, o solo con il dizionario.
///
/// Solo per il pannello di test. Non manda niente da nessuna parte: le frasi di prova sono
/// scritte qui, non vengono dai dati della persona. Con `requestingAssets` chiede ad Apple di
/// scaricare le risorse che mancano (è l'unico caso in cui usa la rete), e poi riprova.
@MainActor
enum LanguageProbe {
    static let fileName = "prova-lingua.txt"

    private static let italian = NLLanguage.italian

    static func run(requestingAssets: Bool) async -> [String] {
        var lines = ["PROVA DEGLI STRUMENTI DELLA LINGUA",
                     "\(UIDevice.current.model), iOS \(UIDevice.current.systemVersion) · \(Date.now.formatted(date: .abbreviated, time: .shortened))",
                     "Lingue del telefono: \(Locale.preferredLanguages.prefix(3).joined(separator: ", "))",
                     ""]
        lines += offlineReport(title: "SENZA SCARICARE NIENTE")

        if requestingAssets {
            lines.append("")
            lines.append("RICHIESTA DELLE RISORSE AD APPLE")
            for scheme in [NLTagScheme.lemma, .lexicalClass, .nameType] {
                let result = try? await NLTagger.requestAssets(for: italian, tagScheme: scheme)
                lines.append("\(scheme.rawValue): \(describe(result))")
            }
            if let contextual = NLContextualEmbedding(language: italian) {
                let result = try? await contextual.requestAssets()
                lines.append("embedding contestuale: \(describe(result))")
            }
            lines.append("")
            lines += offlineReport(title: "DOPO LA RICHIESTA")
        }
        return lines
    }

    /// Scrive il resoconto nei Documenti dell'app: dal Mac si legge con `simctl get_app_container`.
    static func write(_ lines: [String]) {
        guard let folder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else { return }
        try? lines.joined(separator: "\n").write(to: folder.appendingPathComponent(fileName), atomically: true, encoding: .utf8)
    }

    // MARK: - Le prove

    private static func offlineReport(title: String) -> [String] {
        var lines = [title]
        let schemes = NLTagger.availableTagSchemes(for: .word, language: italian).map(\.rawValue).sorted()
        lines.append("Schemi per l'italiano: \(schemes.joined(separator: ", "))")

        lines.append("")
        lines.append("Forma base delle parole:")
        let words = ["stanchissima", "dormito", "litigato", "riunioni", "esami", "sorelle", "agitata", "dormivo", "preoccupata", "colloqui"]
        lines += timed { words.map { "  \($0) → \(tag($0, scheme: .lemma)) [\(tag($0, scheme: .lexicalClass))]" } }

        let sentence = "Ieri ho litigato con mia sorella e stanotte ho dormito malissimo, sono stanchissima."
        lines.append("In una frase: " + tags(in: sentence, scheme: .lemma))

        lines.append("")
        let people = "Nel pomeriggio vedo Marta e poi chiamo Giulia."
        lines.append("Nomi di persona in «\(people)»: " + names(in: people))

        lines.append("")
        lines.append("Vicinanza fra parole (0 = uguali, 2 = opposte):")
        if let embedding = NLEmbedding.wordEmbedding(for: italian) {
            let pairs = [("stanco", "esausto"), ("stanco", "felice"), ("ansia", "paura"), ("ansia", "tavolo"),
                         ("riunione", "incontro"), ("dormire", "sonno")]
            lines += pairs.map { "  \($0.0) ~ \($0.1): \(format(embedding.distance(between: $0.0, and: $0.1)))" }
        } else {
            lines.append("  non disponibile")
        }

        lines.append("")
        lines.append("Vicinanza fra frasi:")
        let base = "sono a pezzi"
        let others = ["sono esausta", "sono stanchissimo", "sono felice", "oggi ho una riunione", "ho dormito malissimo"]
        if let embedding = NLEmbedding.sentenceEmbedding(for: italian) {
            lines += others.map { "  «\(base)» ~ «\($0)»: \(format(embedding.distance(between: base, and: $0)))" }
        } else {
            lines.append("  non disponibile")
        }

        lines.append("")
        if let contextual = NLContextualEmbedding(language: italian) {
            lines.append("Embedding contestuale: presente, \(contextual.dimension) dimensioni, risorse sul telefono: \(contextual.hasAvailableAssets ? "sì" : "no")")
            if contextual.hasAvailableAssets, (try? contextual.load()) != nil {
                lines += timed {
                    let reference = meanVector(base, contextual)
                    return others.map { "  «\(base)» ~ «\($0)»: \(format(cosineDistance(reference, meanVector($0, contextual))))" }
                }
            }
        } else {
            lines.append("Embedding contestuale: non disponibile")
        }
        return lines
    }

    // MARK: - Aiutini

    private static func tag(_ word: String, scheme: NLTagScheme) -> String {
        let tagger = NLTagger(tagSchemes: [scheme])
        tagger.string = word
        tagger.setLanguage(italian, range: word.startIndex..<word.endIndex)
        return tagger.tag(at: word.startIndex, unit: .word, scheme: scheme).0?.rawValue ?? "—"
    }

    private static func tags(in text: String, scheme: NLTagScheme) -> String {
        let tagger = NLTagger(tagSchemes: [scheme])
        tagger.string = text
        tagger.setLanguage(italian, range: text.startIndex..<text.endIndex)
        var parts: [String] = []
        tagger.enumerateTags(in: text.startIndex..<text.endIndex, unit: .word, scheme: scheme,
                             options: [.omitPunctuation, .omitWhitespace]) { tag, range in
            parts.append("\(text[range])→\(tag?.rawValue ?? "—")")
            return true
        }
        return parts.joined(separator: " ")
    }

    private static func names(in text: String) -> String {
        let tagger = NLTagger(tagSchemes: [.nameType])
        tagger.string = text
        tagger.setLanguage(italian, range: text.startIndex..<text.endIndex)
        var found: [String] = []
        tagger.enumerateTags(in: text.startIndex..<text.endIndex, unit: .word, scheme: .nameType,
                             options: [.omitPunctuation, .omitWhitespace, .joinNames]) { tag, range in
            if let tag, [.personalName, .placeName, .organizationName].contains(tag) {
                found.append("\(text[range]) (\(tag.rawValue))")
            }
            return true
        }
        return found.isEmpty ? "nessuno riconosciuto" : found.joined(separator: ", ")
    }

    /// La media dei vettori delle parole: una misura grezza della frase, solo per la prova.
    private static func meanVector(_ text: String, _ model: NLContextualEmbedding) -> [Double] {
        guard let result = try? model.embeddingResult(for: text, language: italian) else { return [] }
        var sum = [Double](repeating: 0, count: model.dimension)
        var count = 0
        result.enumerateTokenVectors(in: text.startIndex..<text.endIndex) { vector, _ in
            for index in vector.indices where index < sum.count { sum[index] += vector[index] }
            count += 1
            return true
        }
        return sum.map { $0 / Double(max(count, 1)) }
    }

    private static func cosineDistance(_ a: [Double], _ b: [Double]) -> Double {
        guard a.count == b.count, !a.isEmpty else { return .nan }
        let dot = zip(a, b).map(*).reduce(0, +)
        let norms = sqrt(a.map { $0 * $0 }.reduce(0, +)) * sqrt(b.map { $0 * $0 }.reduce(0, +))
        return norms == 0 ? .nan : 1 - dot / norms
    }

    private static func timed(_ work: () -> [String]) -> [String] {
        let start = Date.now
        let lines = work()
        return lines + ["  (\(Int(Date.now.timeIntervalSince(start) * 1000)) ms)"]
    }

    private static func format(_ value: Double) -> String { String(format: "%.3f", value) }

    private static func describe(_ result: NLTagger.AssetsResult?) -> String {
        switch result {
        case .available: "disponibile"
        case .notAvailable: "non disponibile"
        case .error: "errore"
        case nil: "errore"
        @unknown default: "sconosciuto"
        }
    }

    private static func describe(_ result: NLContextualEmbedding.AssetsResult?) -> String {
        switch result {
        case .available: "disponibile"
        case .notAvailable: "non disponibile"
        case .error: "errore"
        case nil: "errore"
        @unknown default: "sconosciuto"
        }
    }
}

/// La prova, dal pannello di test: il resoconto a schermo, da fotografare o da leggere.
struct LanguageProbeView: View {
    @State private var lines: [String] = []
    @State private var running = false

    var body: some View {
        List {
            Section {
                Button("Prova senza rete") { start(requestingAssets: false) }
                Button("Chiedi le risorse ad Apple e riprova") { start(requestingAssets: true) }
            } footer: {
                Text("Le frasi di prova sono scritte nell'app, non vengono dai tuoi dati. Solo il secondo tasto usa la rete, per scaricare i modelli di Apple.")
            }
            if running { ProgressView() }
            Section {
                ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                    Text(line).font(.footnote.monospaced()).textSelection(.enabled)
                }
            }
        }
        .navigationTitle("Lingua")
    }

    private func start(requestingAssets: Bool) {
        running = true
        Task {
            let result = await LanguageProbe.run(requestingAssets: requestingAssets)
            LanguageProbe.write(result)
            lines = result
            running = false
        }
    }
}
#endif
