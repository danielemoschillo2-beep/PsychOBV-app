import SwiftUI

/// I quattro puntini del codice e il tastierino. Lo usano la schermata di blocco e le
/// impostazioni (scegliere, confermare, cambiare il codice).
///
/// Quando le cifre sono quattro chiama `onComplete` e si svuota da solo. Se il codice era
/// sbagliato, chi lo usa cambia `mistakes`: i puntini tremano e il telefono dà un colpo.
struct PinPad: View {
    var length: Int = AppLock.codeLength
    /// Cambia a ogni codice sbagliato: fa tremare i puntini.
    var mistakes: Int = 0
    var isDisabled: Bool = false
    /// Il tasto in basso a sinistra (Face ID), se c'è.
    var biometryName: String? = nil
    var onBiometry: () -> Void = {}
    let onComplete: (String) -> Void

    @Environment(\.colorScheme) private var colorScheme
    @State private var code = ""
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shake: CGFloat = 0

    var body: some View {
        VStack(spacing: 44) {
            dots
                .modifier(Shake(amount: shake))
                .onChange(of: mistakes) {
                    // Il codice sbagliato si sente già con la vibrazione.
                    guard !reduceMotion else { return }
                    withAnimation(.linear(duration: 0.4)) { shake += 1 }
                }
                .sensoryFeedback(.error, trigger: mistakes)

            keypad
                .opacity(isDisabled ? 0.35 : 1)
                .disabled(isDisabled)
        }
    }

    private var dots: some View {
        HStack(spacing: 20) {
            ForEach(0..<length, id: \.self) { index in
                Circle()
                    .fill(index < code.count ? AppColors.ink.opacity(0.85) : Color.clear)
                    .overlay(Circle().strokeBorder(AppColors.ink.opacity(0.35), lineWidth: 1.2))
                    .frame(width: 14, height: 14)
            }
        }
        .animation(.easeOut(duration: 0.12), value: code.count)
        .accessibilityElement()
        .accessibilityLabel("Codice")
        .accessibilityValue("\(code.count) cifre su \(length)")
    }

    private var keypad: some View {
        VStack(spacing: 16) {
            ForEach([[1, 2, 3], [4, 5, 6], [7, 8, 9]], id: \.self) { row in
                HStack(spacing: 26) {
                    ForEach(row, id: \.self) { digit in key("\(digit)") }
                }
            }
            HStack(spacing: 26) {
                if let biometryName {
                    Button(action: onBiometry) {
                        Image(systemName: biometryName == "Touch ID" ? "touchid" : "faceid")
                            .font(.system(size: 26, weight: .light))
                            .foregroundStyle(AppColors.secondaryText(0.7))
                            .frame(width: 76, height: 76)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Usa \(biometryName)")
                } else {
                    Color.clear.frame(width: 76, height: 76)
                }
                key("0")
                Button {
                    guard !code.isEmpty else { return }
                    code.removeLast()
                } label: {
                    Image(systemName: "delete.left")
                        .font(.system(size: 22, weight: .light))
                        .foregroundStyle(AppColors.ink.opacity(code.isEmpty ? 0.2 : 0.7))
                        .frame(width: 76, height: 76)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Cancella")
            }
        }
    }

    private func key(_ digit: String) -> some View {
        Button {
            guard code.count < length else { return }
            Haptics.soft()
            code.append(digit)
            if code.count == length {
                let complete = code
                // Un attimo per vedere il quarto puntino pieno, poi si svuota.
                Task {
                    try? await Task.sleep(for: .milliseconds(120))
                    code = ""
                    onComplete(complete)
                }
            }
        } label: {
            Text(digit)
                .font(.app(30))
                .monospacedDigit()
                .foregroundStyle(AppColors.ink)
                .frame(width: 76, height: 76)
                .background(Circle().fill(AppColors.surface(0.7)))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(digit)
    }
}

/// Il tremolio dei puntini dopo un codice sbagliato.
private struct Shake: GeometryEffect {
    var amount: CGFloat
    var animatableData: CGFloat {
        get { amount }
        set { amount = newValue }
    }

    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: 9 * sin(amount * .pi * 6), y: 0))
    }
}
