import SwiftUI
import ContactsUI

/// Il contatto scelto dalla rubrica: il nome come lo chiama la rubrica e il numero toccato.
struct PickedContact {
    let firstName: String
    let phone: String
}

/// La riga «Scegli dai contatti» sotto nome e relazione della persona di fiducia (2e e
/// impostazioni). Serve a «Parliamone»: con il numero, «Manda» apre Messaggi già indirizzato,
/// e nel momento peggiore non si deve cercare nessuno.
///
/// Usa la scelta di sistema: **l'app non legge la rubrica** e non chiede il permesso, riceve
/// solo il contatto che la persona tocca. Il numero resta sul telefono, cifrato come il nome.
struct TrustedPhoneRow: View {
    @Binding var name: String
    @Binding var phone: String

    @State private var picking = false

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: phone.isEmpty ? "person.crop.circle.badge.plus" : "phone")
                .font(.system(size: 17))
                .foregroundStyle(AppColors.smallText(0.55))

            if phone.isEmpty {
                Button("Scegli dai contatti") { picking = true }
                    .font(.app(16))
                    .foregroundStyle(AppColors.ink)
                Spacer(minLength: 0)
            } else {
                Text(phone)
                    .font(.app(16))
                    .foregroundStyle(AppColors.ink)
                    .lineLimit(1)
                Spacer(minLength: 8)
                Button("Cambia") { picking = true }
                    .font(.app(15))
                    .foregroundStyle(AppColors.smallText(0.55))
                Button {
                    Haptics.soft()
                    phone = ""
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(AppColors.smallText(0.45))
                        .frame(width: 32, height: 32)
                }
                .accessibilityLabel("Togli il numero")
            }
        }
        .buttonStyle(.plain)
        .contactPicker(isPresented: $picking) { contact in
            phone = contact.phone
            // Il nome scritto a mano vince: «Mamma» resta «Mamma» anche se in rubrica è «Anna».
            if name.trimmingCharacters(in: .whitespaces).isEmpty { name = contact.firstName }
        }
    }
}

extension View {
    /// Apre la scelta di un contatto della rubrica. Se il contatto ha più numeri si sceglie quale;
    /// quelli senza numero non si possono toccare.
    func contactPicker(isPresented: Binding<Bool>, onPick: @escaping (PickedContact) -> Void) -> some View {
        background(ContactPickerPresenter(isPresented: isPresented, onPick: onPick))
    }
}

/// La scelta dei contatti di iOS va presentata, non incastrata in una vista: questo
/// controller vuoto sta dietro la riga e la presenta quando serve.
private struct ContactPickerPresenter: UIViewControllerRepresentable {
    @Binding var isPresented: Bool
    let onPick: (PickedContact) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    func makeUIViewController(context: Context) -> UIViewController { UIViewController() }

    func updateUIViewController(_ host: UIViewController, context: Context) {
        context.coordinator.parent = self
        guard isPresented, host.presentedViewController == nil else { return }
        let picker = CNContactPickerViewController()
        picker.delegate = context.coordinator
        picker.displayedPropertyKeys = [CNContactPhoneNumbersKey]
        picker.predicateForEnablingContact = NSPredicate(format: "phoneNumbers.@count > 0")
        // Con un numero solo basta toccare il nome; con più numeri si apre la scheda e si sceglie.
        picker.predicateForSelectionOfContact = NSPredicate(format: "phoneNumbers.@count == 1")
        host.present(picker, animated: true)
    }

    final class Coordinator: NSObject, CNContactPickerDelegate {
        var parent: ContactPickerPresenter

        init(parent: ContactPickerPresenter) { self.parent = parent }

        func contactPickerDidCancel(_ picker: CNContactPickerViewController) {
            parent.isPresented = false
        }

        func contactPicker(_ picker: CNContactPickerViewController, didSelect contact: CNContact) {
            finish(contact, phone: contact.phoneNumbers.first?.value)
        }

        func contactPicker(_ picker: CNContactPickerViewController, didSelect contactProperty: CNContactProperty) {
            finish(contactProperty.contact, phone: contactProperty.value as? CNPhoneNumber)
        }

        private func finish(_ contact: CNContact, phone: CNPhoneNumber?) {
            parent.isPresented = false
            guard let phone else { return }
            let first = contact.givenName.isEmpty
                ? (CNContactFormatter.string(from: contact, style: .fullName) ?? "")
                : contact.givenName
            parent.onPick(PickedContact(firstName: first, phone: phone.stringValue))
        }
    }
}
