import Foundation
import Speech
import AVFoundation
import Observation
import os

/// Dettatura per il racconto del mattino, le parole della sera e i pensieri del momento
/// (specifica, «Dettatura vocale»).
///
/// Regole di privacy, non negoziabili:
/// - la trascrizione avviene **solo sul telefono** (`requiresOnDeviceRecognition`);
///   se il telefono non la supporta per l'italiano, la dettatura **non si offre** e non
///   si ripiega mai su un servizio remoto;
/// - l'audio non viene salvato: i buffer passano al riconoscitore e basta;
/// - i permessi si chiedono solo al primo tocco sul microfono, mai all'apertura.
@Observable
@MainActor
final class DictationController {
    enum State: Equatable {
        case idle
        case listening
        /// Permesso negato per microfono o riconoscimento vocale.
        case denied
        /// Qualcosa si è interrotto (audio occupato, riconoscitore non pronto).
        case failed
    }

    private(set) var state: State = .idle

    /// `true` se su questo telefono si può trascrivere in italiano senza rete.
    let isAvailable: Bool

    private let recognizer: SFSpeechRecognizer?
    private var audioEngine: AVAudioEngine?
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?

    /// Le frasi già chiuse in questa sessione di ascolto (vedi `merge`).
    private var committed = ""
    /// L'ultima trascrizione ricevuta dal riconoscitore, così com'era.
    private var lastTranscript = ""
    /// `true` se il riconoscitore ha segnalato che quella frase era finita.
    private var lastUtteranceEnded = false
    /// Cambia a ogni tocco sul microfono: le risposte in ritardo di un ascolto precedente
    /// vengono ignorate, altrimenti potrebbero riscrivere il testo di quello nuovo.
    private var sessionID = UUID()
    /// La persona vuole ascoltare: `false` appena tocca di nuovo il microfono. Serve perché
    /// l'audio si accende in sottofondo, e nel frattempo lei può aver già cambiato idea.
    private var wantsToListen = false

    /// Accendere e spegnere l'audio può fermare lo schermo per un attimo, e iOS chiede di non
    /// farlo dal thread dell'interfaccia: lo si fa qui, su una coda sola, così accensione e
    /// spegnimento restano sempre nell'ordine in cui sono stati chiesti.
    nonisolated private static let audioQueue = DispatchQueue(label: "com.danielemoschillo.PsychOBV.dictation.audio")

    private static let logger = Logger(subsystem: "com.danielemoschillo.PsychOBV", category: "dictation")

    init(locale: Locale = Locale(identifier: "it-IT")) {
        let recognizer = SFSpeechRecognizer(locale: locale)
        self.recognizer = recognizer
        self.isAvailable = recognizer?.supportsOnDeviceRecognition ?? false
    }

    /// Avvia l'ascolto. `onText` riceve la trascrizione **dell'intera sessione** a ogni
    /// aggiornamento (non solo l'ultimo pezzo): chi la usa sostituisce, non accoda.
    /// Anche dopo una pausa: le frasi già dettate restano dentro (vedi `merge`).
    func start(onText: @escaping (String) -> Void) async {
        // `wantsToListen`: un secondo tocco mentre l'audio si sta ancora accendendo non ne avvia un altro.
        guard isAvailable, state != .listening, !wantsToListen, let recognizer else { return }
        let session = UUID()
        sessionID = session
        wantsToListen = true

        guard await Self.requestSpeechPermission(), await AVAudioApplication.requestRecordPermission() else {
            wantsToListen = false
            state = .denied
            return
        }

        do {
            try await Self.activateAudio()
            // Mentre l'audio si accendeva, la dettatura può essere già stata fermata.
            guard wantsToListen else {
                Self.deactivateAudio()
                return
            }

            let request = SFSpeechAudioBufferRecognitionRequest()
            request.requiresOnDeviceRecognition = true   // mai in rete
            request.shouldReportPartialResults = true
            request.addsPunctuation = true

            let engine = AVAudioEngine()
            Self.installTap(on: engine.inputNode, feeding: request)
            engine.prepare()
            try engine.start()

            self.request = request
            self.audioEngine = engine
            committed = ""
            lastTranscript = ""
            lastUtteranceEnded = false
            // Riferimento forte: il ciclo si chiude in `stop()`, che azzera `task`.
            self.task = Self.recognitionTask(recognizer: recognizer, request: request) { text, utteranceEnded, isFinal, failed in
                Task { @MainActor in
                    guard self.sessionID == session else { return }
                    if let text { onText(self.merge(text, utteranceEnded: utteranceEnded)) }
                    // Solo se stava ancora ascoltando: dopo uno stop voluto il riconoscitore
                    // risponde con «annullato», che non è un errore da mostrare.
                    if (failed || isFinal) && self.state == .listening { self.stop(failed: failed) }
                }
            }
            state = .listening
        } catch {
            Self.logger.error("Dettatura non avviata: \(error.localizedDescription, privacy: .public)")
            stop(failed: true)
        }
    }

    func stop() {
        stop(failed: false)
    }

    private func stop(failed: Bool) {
        wantsToListen = false
        audioEngine?.stop()
        audioEngine?.inputNode.removeTap(onBus: 0)
        request?.endAudio()
        task?.finish()
        audioEngine = nil
        request = nil
        task = nil
        Self.deactivateAudio()
        if state == .listening || failed {
            state = failed ? .failed : .idle
        }
    }

    /// Accende l'audio per registrare, sulla coda dell'audio; il check-in aspetta senza bloccare lo schermo.
    nonisolated private static func activateAudio() async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            audioQueue.async {
                do {
                    let audioSession = AVAudioSession.sharedInstance()
                    try audioSession.setCategory(.record, mode: .measurement, options: .duckOthers)
                    try audioSession.setActive(true, options: .notifyOthersOnDeactivation)
                    continuation.resume()
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    /// Spegne l'audio e restituisce il suono alle altre app, sulla coda dell'audio.
    nonisolated private static func deactivateAudio() {
        audioQueue.async {
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        }
    }

    // MARK: - Frasi dopo una pausa

    /// Sul telefono, dopo una pausa, il riconoscitore chiude la frase e **ricomincia la
    /// trascrizione da capo**: il testo nuovo non contiene più quello di prima. Prima di questa
    /// correzione la seconda frase prendeva il posto della prima.
    ///
    /// Qui ci si accorge del ricominciare e si mette al sicuro la frase precedente. Ricominciare
    /// vuol dire: le prime parole non sono più quelle di prima, **e** il riconoscitore aveva
    /// segnalato la fine della frase oppure il testo si è accorciato. La seconda condizione
    /// evita di scambiare per frase nuova una normale correzione («Ogni» che diventa «Oggi mi»).
    private func merge(_ transcript: String, utteranceEnded: Bool) -> String {
        if !lastTranscript.isEmpty,
           !Self.continues(lastTranscript, with: transcript),
           lastUtteranceEnded || Self.words(transcript).count < Self.words(lastTranscript).count {
            committed = Self.join(committed, lastTranscript)
        }
        lastTranscript = transcript
        lastUtteranceEnded = utteranceEnded
        return Self.join(committed, transcript)
    }

    /// `true` se `next` comincia con le stesse prime parole di `previous` (senza badare a
    /// maiuscole e punteggiatura, che il riconoscitore aggiusta strada facendo).
    nonisolated static func continues(_ previous: String, with next: String) -> Bool {
        let old = words(previous), new = words(next)
        let checked = min(2, old.count, new.count)
        guard checked > 0 else { return true }
        return Array(old.prefix(checked)) == Array(new.prefix(checked))
    }

    nonisolated static func words(_ text: String) -> [String] {
        text.lowercased()
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
    }

    nonisolated static func join(_ a: String, _ b: String) -> String {
        let a = a.trimmingCharacters(in: .whitespacesAndNewlines)
        let b = b.trimmingCharacters(in: .whitespacesAndNewlines)
        if a.isEmpty { return b }
        if b.isEmpty { return a }
        return a + " " + b
    }

    // MARK: - Fuori dal main actor
    //
    // Il tap audio e le risposte del riconoscitore arrivano su code di sistema:
    // queste funzioni non sono legate al main actor, e tornano al main solo con `Task { @MainActor }`.

    nonisolated private static func installTap(on node: AVAudioInputNode, feeding request: SFSpeechAudioBufferRecognitionRequest) {
        let format = node.outputFormat(forBus: 0)
        node.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
            request.append(buffer)
        }
    }

    nonisolated private static func recognitionTask(
        recognizer: SFSpeechRecognizer,
        request: SFSpeechAudioBufferRecognitionRequest,
        handler: @escaping @Sendable (_ text: String?, _ utteranceEnded: Bool, _ isFinal: Bool, _ failed: Bool) -> Void
    ) -> SFSpeechRecognitionTask {
        recognizer.recognitionTask(with: request) { result, error in
            handler(
                result?.bestTranscription.formattedString,
                // I metadati arrivano solo quando il riconoscitore considera chiusa una frase.
                result?.speechRecognitionMetadata != nil,
                result?.isFinal ?? false,
                error != nil && result == nil
            )
        }
    }

    nonisolated private static func requestSpeechPermission() async -> Bool {
        switch SFSpeechRecognizer.authorizationStatus() {
        case .authorized: return true
        case .denied, .restricted: return false
        case .notDetermined:
            return await withCheckedContinuation { continuation in
                SFSpeechRecognizer.requestAuthorization { status in
                    continuation.resume(returning: status == .authorized)
                }
            }
        @unknown default: return false
        }
    }
}
