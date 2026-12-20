import SwiftUI

/// Il microfono tondo nell'angolo di un campo di testo: tocca per dettare, tocca di nuovo per
/// fermare. La trascrizione si **aggiunge** a quello che c'era già scritto quando è partita.
///
/// Stesse regole ovunque (vedi `DictationController`): solo sul telefono, e se il telefono non
/// sa trascrivere senza rete il pulsante non va mostrato affatto — lo decide chi lo usa,
/// guardando `dictation.isAvailable`.
struct DictationButton: View {
    let dictation: DictationController
    @Binding var text: String
    /// Prima di cominciare ad ascoltare (es. chiudere la tastiera).
    var onStart: () -> Void = {}
    /// È arrivata almeno una parola dettata.
    var onDictated: () -> Void = {}

    @Environment(\.colorScheme) private var colorScheme
    /// Testo presente quando è partita la dettatura: la trascrizione si aggiunge dopo.
    @State private var textBeforeDictation = ""

    var body: some View {
        let listening = dictation.state == .listening
        Button {
            if listening {
                dictation.stop()
            } else {
                onStart()
                textBeforeDictation = text.trimmingCharacters(in: .whitespacesAndNewlines)
                Task {
                    await dictation.start { transcript in
                        guard !transcript.isEmpty else { return }
                        onDictated()
                        text = textBeforeDictation.isEmpty
                            ? transcript
                            : textBeforeDictation + " " + transcript
                    }
                }
            }
        } label: {
            Image(systemName: listening ? "stop.fill" : "mic")
                .font(.system(size: 17, weight: .medium))
                .foregroundStyle(listening ? Color.white : AppColors.ink.opacity(0.7))
                .frame(width: 44, height: 44)
                .background(
                    Circle().fill(listening ? AppColors.ink : AppColors.surface(0.85))
                )
                .overlay {
                    if listening {
                        PulsingRing()
                    }
                }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(listening ? "Ferma la dettatura" : "Detta")
    }
}

/// I messaggi sotto il campo quando la dettatura non va.
struct DictationHint: View {
    let state: DictationController.State

    var body: some View {
        switch state {
        case .denied:
            hint("Per dettare serve il permesso del microfono, nelle Impostazioni di iOS.")
        case .failed:
            hint("La dettatura si è interrotta. Puoi riprovare o scrivere.")
        case .idle, .listening:
            EmptyView()
        }
    }

    private func hint(_ text: String) -> some View {
        Text(text)
            .font(.app(14))
            .foregroundStyle(AppColors.smallText(0.5))
    }
}

/// Anello che si allarga e svanisce attorno al microfono mentre ascolta.
private struct PulsingRing: View {
    @State private var expanded = false

    var body: some View {
        Circle()
            .stroke(AppColors.ink.opacity(expanded ? 0 : 0.35), lineWidth: 2)
            .scaleEffect(expanded ? 1.6 : 1)
            .onAppear {
                withAnimation(.easeOut(duration: 1.2).repeatForever(autoreverses: false)) {
                    expanded = true
                }
            }
            .allowsHitTesting(false)
    }
}
