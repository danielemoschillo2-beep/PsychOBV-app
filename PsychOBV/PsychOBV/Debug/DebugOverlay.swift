#if DEBUG
import SwiftUI
import UIKit

extension Notification.Name {
    static let debugDeviceShaken = Notification.Name("debugDeviceShaken")
}

/// Scuotere il telefono apre il pannello. Utile quando il pulsante laterale è nascosto
/// per fare screenshot puliti.
extension UIWindow {
    open override func motionEnded(_ motion: UIEvent.EventSubtype, with event: UIEvent?) {
        if motion == .motionShake {
            NotificationCenter.default.post(name: .debugDeviceShaken, object: nil)
        }
        super.motionEnded(motion, with: event)
    }
}

/// Aggancia il pulsante laterale e il pannello a tutta l'app.
struct DebugOverlayModifier: ViewModifier {
    @Bindable private var settings = DebugSettings.shared
    private let clock = AppClock.shared

    func body(content: Content) -> some View {
        content
            .overlay {
                if !settings.isButtonHidden {
                    // Fuori dall'area sicura: la linguetta sta all'altezza della barra home,
                    // sotto i pulsanti principali di ogni schermata.
                    ZStack(alignment: .bottomTrailing) {
                        Color.clear.allowsHitTesting(false)
                        handle
                    }
                    .ignoresSafeArea(edges: .bottom)
                }
            }
            .sheet(isPresented: $settings.isPanelPresented) {
                DebugPanelView()
                    .appTextScale()
            }
            .onReceive(NotificationCenter.default.publisher(for: .debugDeviceShaken)) { _ in
                settings.isPanelPresented = true
            }
    }

    /// Linguetta sul bordo destro, in basso. Arancione quando la data è spostata, così non ci si dimentica di essere "nel futuro".
    private var handle: some View {
        Button {
            settings.isPanelPresented = true
        } label: {
            VStack(spacing: 2) {
                Image(systemName: "ladybug.fill")
                    .font(.system(size: 12, weight: .semibold))
                if clock.isShifted {
                    Text(shiftLabel)
                        .font(.system(size: 9, weight: .bold).monospacedDigit())
                }
            }
            .foregroundStyle(.white)
            .padding(.leading, 5)
            .padding(.trailing, 10)
            .padding(.vertical, 8)
            .background(
                UnevenRoundedRectangle(topLeadingRadius: 10, bottomLeadingRadius: 10)
                    .fill(clock.isShifted ? Color.orange : Color.black.opacity(0.35))
            )
        }
        .buttonStyle(.plain)
        .offset(x: 4, y: -30)
        .accessibilityLabel("Strumenti di test")
        .accessibilityIdentifier("debugHandle")
    }

    private var shiftLabel: String {
        let days = Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: .now), to: clock.today).day ?? 0
        return days == 0 ? "ora" : (days > 0 ? "+\(days)g" : "\(days)g")
    }
}

extension View {
    func debugOverlay() -> some View { modifier(DebugOverlayModifier()) }
}
#endif
