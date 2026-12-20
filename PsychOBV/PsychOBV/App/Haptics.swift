import CoreHaptics
import UIKit

/// Vibrazioni dell'app. Solo sensazioni morbide: mai vibrazioni di errore o di avviso,
/// che sarebbero il linguaggio della punizione. iOS le spegne da solo se la persona ha
/// disattivato il feedback aptico di sistema.
///
/// Si usano i generatori di UIKit e non `.sensoryFeedback`: diverse vibrazioni partono
/// proprio mentre la schermata se ne va, e un modificatore legato alla vista rischia di perderle.
enum Haptics {
    private static let softImpact = UIImpactFeedbackGenerator(style: .soft)

    /// Da chiamare quando una vibrazione sta per servire: riduce il ritardo del primo colpo.
    static func prepare() {
        softImpact.prepare()
    }

    /// Un tocco morbido: «Avanti», «Ho finito», «Teniamolo».
    static func soft() {
        softImpact.impactOccurred(intensity: 0.8)
    }

    /// Più leggero ancora: il cambio di fase del respiro (7b), per seguirlo a occhi chiusi.
    static func breath() {
        softImpact.impactOccurred(intensity: 0.45)
    }
}

// MARK: - Cursore dell'umore

/// I «tic» delle tacche e il colpo di fine corsa del cursore dell'umore.
///
/// Motore aptico vero e non il selettore di iOS: il selettore, scorrendo veloce, salta dei
/// colpi e arriva un filo in ritardo. Il motore si accende quando si appoggia il dito
/// (`prepare`), così il primo tic è già pronto.
final class SliderHaptic {
    private var engine: CHHapticEngine?
    private var tickPlayer: CHHapticPatternPlayer?
    private var edgePlayer: CHHapticPatternPlayer?
    private let fallbackTick = UISelectionFeedbackGenerator()
    private let fallbackEdge = UIImpactFeedbackGenerator(style: .heavy)

    private var supported: Bool { CHHapticEngine.capabilitiesForHardware().supportsHaptics }

    /// Il tic di ogni tacca. Era 0.55 / 0.75: sul telefono troppo forte.
    private static let tickIntensity: Float = 0.38
    private static let tickSharpness: Float = 0.6

    func prepare() {
        guard supported else {
            fallbackTick.prepare()
            fallbackEdge.prepare()
            return
        }
        do {
            if engine == nil {
                let engine = try CHHapticEngine()
                engine.playsHapticsOnly = true     // niente audio: meno ritardo
                engine.isAutoShutdownEnabled = true
                // Se iOS azzera il motore i giocatori vanno rifatti; se lo spegne per inattività
                // restano validi e il motore riparte al prossimo `prepare`.
                engine.resetHandler = { [weak self] in self?.dropPlayers() }
                self.engine = engine
            }
            try engine?.start()
            if tickPlayer == nil { tickPlayer = try makeTickPlayer() }
            if edgePlayer == nil { edgePlayer = try makeEdgePlayer() }
        } catch {
            dropPlayers()
        }
    }

    /// Una tacca attraversata. Se il dito ne ha superate più d'una nello stesso istante,
    /// arrivano altrettanti colpi ravvicinati (al massimo quattro: di più sarebbe un ronzio).
    func tick(count: Int = 1) {
        guard count > 0 else { return }
        let played = play {
            if count == 1, let tickPlayer = self.tickPlayer {
                try tickPlayer.start(atTime: CHHapticTimeImmediate)
            } else {
                let events = (0..<min(count, 4)).map { i in
                    Self.transient(at: Double(i) * 0.018, intensity: Self.tickIntensity, sharpness: Self.tickSharpness)
                }
                guard let player = try self.engine?.makePlayer(with: CHHapticPattern(events: events, parameters: []))
                else { throw CocoaError(.featureUnsupported) }
                try player.start(atTime: CHHapticTimeImmediate)
            }
        }
        if !played { fallbackTick.selectionChanged() }
    }

    /// Fine corsa: un colpo pieno e secco, con un piccolo rimbalzo subito dopo.
    func edge() {
        let played = play {
            guard let edgePlayer = self.edgePlayer else { throw CocoaError(.featureUnsupported) }
            try edgePlayer.start(atTime: CHHapticTimeImmediate)
        }
        if !played { fallbackEdge.impactOccurred(intensity: 1) }
    }

    /// Prova a suonare; se il motore si era spento o azzerato lo riaccende e riprova una volta.
    private func play(_ attempt: () throws -> Void) -> Bool {
        guard supported else { return false }
        if engine == nil || tickPlayer == nil || edgePlayer == nil { prepare() }
        do {
            try attempt()
            return true
        } catch {
            dropPlayers()
            prepare()
            return (try? attempt()) != nil
        }
    }

    private func dropPlayers() {
        tickPlayer = nil
        edgePlayer = nil
    }

    private func makeTickPlayer() throws -> CHHapticPatternPlayer? {
        let pattern = try CHHapticPattern(
            events: [Self.transient(at: 0, intensity: Self.tickIntensity, sharpness: Self.tickSharpness)], parameters: [])
        return try engine?.makePlayer(with: pattern)
    }

    private func makeEdgePlayer() throws -> CHHapticPatternPlayer? {
        let pattern = try CHHapticPattern(events: [
            Self.transient(at: 0, intensity: 1, sharpness: 1),
            Self.transient(at: 0.07, intensity: 0.45, sharpness: 0.35),
        ], parameters: [])
        return try engine?.makePlayer(with: pattern)
    }

    private static func transient(at time: TimeInterval, intensity: Float, sharpness: Float) -> CHHapticEvent {
        CHHapticEvent(
            eventType: .hapticTransient,
            parameters: [
                CHHapticEventParameter(parameterID: .hapticIntensity, value: intensity),
                CHHapticEventParameter(parameterID: .hapticSharpness, value: sharpness),
            ],
            relativeTime: time
        )
    }
}

// MARK: - «Fatto» tenuto premuto

/// La vibrazione di «Fatto» tenuto premuto.
///
/// Appena il dito si appoggia arriva **subito un colpetto**: conferma che la pressione è
/// partita. Poi un ronzio che cresce fino al pieno e, a pulsante pieno, un colpo deciso con
/// due battiti che si spengono. Se si lascia prima, si ferma subito.
///
/// Prima il ronzio partiva quasi a zero (0.08) e si sentiva solo dopo mezzo secondo: sul
/// telefono sembrava un ritardo. E il motore si spegneva da solo quando restava fermo, quindi
/// alla pressione doveva riaccendersi. Adesso resta acceso finché si è sulla Home e il colpo
/// iniziale non aspetta mai il motore: se non è pronto, lo dà il generatore di UIKit.
final class HoldHaptic {
    private var engine: CHHapticEngine?
    private var isRunning = false
    private var crescendo: CHHapticAdvancedPatternPlayer?
    private var preparedDuration: TimeInterval?
    /// La pressione in corso: se si lascia mentre il motore si sta ancora accendendo,
    /// il crescendo non deve partire dopo.
    private var pendingPress: UUID?
    private let fallbackTap = UIImpactFeedbackGenerator(style: .medium)
    /// Cresce a ogni accensione e spegnimento: uno spegnimento in ritardo non deve spegnere
    /// un motore riacceso nel frattempo.
    private var warmth = 0

    private var supported: Bool { CHHapticEngine.capabilitiesForHardware().supportsHaptics }

    /// All'apertura della Home: accende il motore e prepara il crescendo, così alla
    /// pressione non resta niente da costruire.
    func warmUp(duration: TimeInterval) {
        warmth += 1
        fallbackTap.prepare()
        guard supported else { return }
        makeEngineIfNeeded()
        engine?.start { [weak self] error in
            DispatchQueue.main.async {
                guard let self, error == nil else { return }
                self.isRunning = true
                self.prepareCrescendo(duration: duration)
            }
        }
    }

    /// All'uscita dalla Home: il motore acceso consuma, non serve tenerlo. Si spegne con un
    /// attimo di ritardo: il pulsante sparisce proprio mentre suona il colpo finale di «Fatto».
    func coolDown() {
        cancel()
        warmth += 1
        let current = warmth
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in
            guard let self, self.warmth == current else { return }
            self.engine?.stop(completionHandler: nil)
            self.isRunning = false
        }
    }

    func begin(duration: TimeInterval) {
        guard supported, let engine else {
            fallbackTap.impactOccurred(intensity: 0.7)
            return
        }
        if isRunning, preparedDuration == duration, let crescendo {
            do {
                try crescendo.seek(toOffset: 0)
                try crescendo.start(atTime: CHHapticTimeImmediate)
                return
            } catch {
                self.crescendo = nil
            }
        }
        // Motore spento (app tornata dallo sfondo) o giocatore perso: il colpetto subito
        // da UIKit, il crescendo appena il motore è pronto.
        fallbackTap.impactOccurred(intensity: 0.7)
        let press = UUID()
        pendingPress = press
        engine.start { [weak self] error in
            DispatchQueue.main.async {
                guard let self, error == nil else { return }
                self.isRunning = true
                self.prepareCrescendo(duration: duration)
                guard self.pendingPress == press else { return }
                try? self.crescendo?.seek(toOffset: 0.08)   // il colpetto c'è già stato
                try? self.crescendo?.start(atTime: CHHapticTimeImmediate)
            }
        }
    }

    func cancel() {
        pendingPress = nil
        try? crescendo?.stop(atTime: CHHapticTimeImmediate)
    }

    /// Pulsante pieno: un colpo pieno e due battiti che si spengono.
    func finish() {
        pendingPress = nil
        try? crescendo?.stop(atTime: CHHapticTimeImmediate)
        guard supported, let engine, isRunning else {
            UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
            return
        }
        do {
            let pattern = try CHHapticPattern(
                events: [Self.hit(0, 1, 0.55), Self.hit(0.14, 0.55, 0.3), Self.hit(0.28, 0.28, 0.2)],
                parameters: []
            )
            try engine.makePlayer(with: pattern).start(atTime: CHHapticTimeImmediate)
        } catch {
            UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
        }
    }

    private func makeEngineIfNeeded() {
        guard engine == nil, let engine = try? CHHapticEngine() else { return }
        engine.playsHapticsOnly = true
        // Resta acceso finché si è sulla Home (lo spegne `coolDown`).
        engine.isAutoShutdownEnabled = false
        engine.stoppedHandler = { [weak self] _ in
            DispatchQueue.main.async { self?.isRunning = false }
        }
        engine.resetHandler = { [weak self] in
            DispatchQueue.main.async {
                self?.isRunning = false
                self?.crescendo = nil
                self?.preparedDuration = nil
            }
        }
        self.engine = engine
    }

    private func prepareCrescendo(duration: TimeInterval) {
        guard crescendo == nil || preparedDuration != duration, let engine else { return }
        do {
            let rumble = CHHapticEvent(
                eventType: .hapticContinuous,
                parameters: [
                    CHHapticEventParameter(parameterID: .hapticIntensity, value: 1),
                    CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.2),
                ],
                relativeTime: 0.05,
                duration: duration - 0.05
            )
            // Si sente da subito (0.28) e cresce regolare fino al pieno.
            let rise = CHHapticParameterCurve(
                parameterID: .hapticIntensityControl,
                controlPoints: [
                    .init(relativeTime: 0, value: 0.28),
                    .init(relativeTime: duration * 0.5, value: 0.5),
                    .init(relativeTime: duration * 0.85, value: 0.8),
                    .init(relativeTime: duration, value: 1),
                ],
                relativeTime: 0
            )
            let sharpen = CHHapticParameterCurve(
                parameterID: .hapticSharpnessControl,
                controlPoints: [
                    .init(relativeTime: 0, value: 0),
                    .init(relativeTime: duration, value: 0.4),
                ],
                relativeTime: 0
            )
            let pattern = try CHHapticPattern(
                events: [Self.hit(0, 0.7, 0.5), rumble],
                parameterCurves: [rise, sharpen]
            )
            crescendo = try engine.makeAdvancedPlayer(with: pattern)
            preparedDuration = duration
        } catch {
            crescendo = nil
            preparedDuration = nil
        }
    }

    private static func hit(_ time: TimeInterval, _ intensity: Float, _ sharpness: Float) -> CHHapticEvent {
        CHHapticEvent(
            eventType: .hapticTransient,
            parameters: [
                CHHapticEventParameter(parameterID: .hapticIntensity, value: intensity),
                CHHapticEventParameter(parameterID: .hapticSharpness, value: sharpness),
            ],
            relativeTime: time
        )
    }
}
