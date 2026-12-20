import Foundation

/// Il messaggio che l'app propone per la persona di fiducia (2f, impostazioni, Parliamone), finché
/// la persona non ne scrive uno suo. Con il proprio nome (passo 6) si presenta: chi lo riceve
/// potrebbe non avere il numero in rubrica.
enum PresetMessage {
    /// «Ciao Marta, sono Daniele. Non sto bene, hai un momento?» Senza uno dei due nomi la frase
    /// si accorcia; senza tutti e due resta «Ciao, non sto bene. Hai un momento?».
    static func suggested(to contact: String?, from name: String?) -> String {
        let contact = clean(contact)
        let name = clean(name)
        let greeting = contact.map { "Ciao \($0)," } ?? "Ciao,"
        if let name {
            return "\(greeting) sono \(name). Non sto bene, hai un momento?"
        }
        return "\(greeting) non sto bene. Hai un momento?"
    }

    private static func clean(_ text: String?) -> String? {
        let trimmed = text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? nil : trimmed
    }
}
