import SwiftUI
import MessageUI

extension View {
    /// Apre Messaggi con il testo già scritto e, se c'è, il numero già messo (Parliamone, 7c).
    /// A mandarlo è sempre la persona: l'app non manda niente da sola.
    ///
    /// Dove Messaggi non può mandare (un iPad senza iMessage, il simulatore) si apre la
    /// condivisione di iOS con lo stesso testo, così si può usare un'altra app.
    /// `onFinish(true)` solo se il messaggio è partito davvero.
    func messageComposer(isPresented: Binding<Bool>, recipient: String?, body: String,
                         onFinish: @escaping (Bool) -> Void) -> some View {
        background(MessageComposerPresenter(isPresented: isPresented, recipient: recipient,
                                            body: body, onFinish: onFinish))
    }
}

private struct MessageComposerPresenter: UIViewControllerRepresentable {
    @Binding var isPresented: Bool
    let recipient: String?
    let body: String
    let onFinish: (Bool) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    func makeUIViewController(context: Context) -> UIViewController { UIViewController() }

    func updateUIViewController(_ host: UIViewController, context: Context) {
        context.coordinator.parent = self
        guard isPresented, host.presentedViewController == nil else { return }

        if MFMessageComposeViewController.canSendText() {
            let composer = MFMessageComposeViewController()
            composer.messageComposeDelegate = context.coordinator
            composer.recipients = recipient.map { [$0] }
            composer.body = body
            host.present(composer, animated: true)
        } else {
            let share = UIActivityViewController(activityItems: [body], applicationActivities: nil)
            share.completionWithItemsHandler = { _, completed, _, _ in
                context.coordinator.finish(sent: completed)
            }
            host.present(share, animated: true)
        }
    }

    final class Coordinator: NSObject, MFMessageComposeViewControllerDelegate {
        var parent: MessageComposerPresenter

        init(parent: MessageComposerPresenter) { self.parent = parent }

        func messageComposeViewController(_ controller: MFMessageComposeViewController,
                                          didFinishWith result: MessageComposeResult) {
            controller.dismiss(animated: true)
            finish(sent: result == .sent)
        }

        func finish(sent: Bool) {
            parent.isPresented = false
            parent.onFinish(sent)
        }
    }
}
