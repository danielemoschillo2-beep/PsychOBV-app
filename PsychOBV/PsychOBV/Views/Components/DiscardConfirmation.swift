import SwiftUI

/// La conferma prima di buttare via del testo scritto (issue #20). Si chiede **solo se c'è
/// davvero qualcosa da perdere**: con il campo vuoto si esce subito, come sempre.
///
/// Il tasto per restare ha il ruolo di «annulla» del sistema: iOS lo tratta come la scelta
/// sicura. Niente rosso: non è un errore, è una scelta.
extension View {
    func confirmDiscard(
        isPresented: Binding<Bool>,
        title: String,
        message: String,
        discardTitle: String,
        keepTitle: String = "Continua a scrivere",
        onDiscard: @escaping () -> Void
    ) -> some View {
        alert(title, isPresented: isPresented) {
            Button(keepTitle, role: .cancel) {}
            Button(discardTitle, action: onDiscard)
        } message: {
            Text(message)
        }
    }
}

extension String {
    /// C'è qualcosa di scritto, spazi e a capo esclusi.
    var hasWrittenText: Bool {
        !trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}
