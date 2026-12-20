import SwiftUI

/// «Fatto» nella Home: non basta un tocco, si tiene premuto. Così non si segna per errore.
///
/// Mentre si tiene premuto, il pulsante **si scioglie sotto il dito**: sparisce a partire dal
/// punto in cui è appoggiato, in un cerchio morbido che si allarga, e lascia per un attimo
/// solo un'ombra del contorno. Intanto `progress` fa allargare le macchie della Home (vedi
/// `HomeView`) e la vibrazione cresce. Se si lascia prima, il pulsante torna; un tocco veloce
/// fa comparire «Tieni premuto».
/// Con VoiceOver resta un'azione normale: tenere premuto lì non è pratico.
///
/// Scelto sul prototipo (variante B). Misure e tempi **di test**, da provare sul telefono.
struct HoldToCompleteButton: View {
    let title: String
    /// 0…1, condiviso con la Home. Si muove sempre dentro un'animazione: chi lo legge si anima insieme.
    @Binding var progress: CGFloat
    let onComplete: () -> Void

    /// Quanto va tenuto premuto.
    static let holdDuration: TimeInterval = 1.3

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var touch: CGPoint?
    /// Il timer che segna «fatto» allo scadere della pressione.
    @State private var holdTask: Task<Void, Never>?
    @State private var pressStart: Date?
    @State private var isCompleted = false
    @State private var showsHint = false
    @State private var hintTask: Task<Void, Never>?
    @State private var haptic = HoldHaptic()

    var body: some View {
        GeometryReader { geo in
            Text(showsHint ? "Tieni premuto" : title)
                .font(.app(17, weight: .medium))
                .contentTransition(.opacity)
                .animation(.easeInOut(duration: 0.25), value: showsHint)
                .modifier(MeltEffect(
                    progress: progress,
                    touch: touch ?? CGPoint(x: geo.size.width / 2, y: geo.size.height / 2),
                    size: geo.size
                ))
        }
        .frame(height: 60)
        .scaleEffect(pressStart != nil && !isCompleted ? 0.985 : 1)
        .animation(.easeOut(duration: 0.15), value: pressStart != nil)
        .contentShape(RoundedRectangle(cornerRadius: AppSpacing.cardRadius))
        // Un solo gesto: sa dove sta il dito (il buco parte da lì) e quando si alza.
        // Il «fatto» lo decide un timer, non un secondo gesto di pressione prolungata:
        // due gesti insieme a volte lasciavano il pulsante pieno senza chiudere.
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { drag in
                    if pressStart == nil {
                        touch = drag.startLocation
                        pressBegan()
                    } else if hypot(drag.translation.width, drag.translation.height) > 40 {
                        pressEnded()   // il dito è scivolato via: vale come lasciare
                    }
                }
                .onEnded { _ in pressEnded() }
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityHint("Segna l'obiettivo di oggi come fatto")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { complete() }
        .onAppear { haptic.warmUp(duration: Self.holdDuration) }
        .onDisappear {
            haptic.coolDown()
            hintTask?.cancel()
            holdTask?.cancel()
        }
    }

    private func pressBegan() {
        guard !isCompleted else { return }
        pressStart = .now
        withAnimation(.easeInOut(duration: 0.2)) { showsHint = false }
        // Prima lo schermo, poi la vibrazione: il pulsante deve rispondere al dito subito.
        // Curva che parte già in movimento e finisce dolce (prima partiva ferma e per
        // un paio di decimi di secondo sembrava non succedere niente).
        withAnimation(.timingCurve(0.2, 0.35, 0.35, 1, duration: Self.holdDuration)) {
            progress = 1
        }
        haptic.begin(duration: Self.holdDuration)
        holdTask?.cancel()
        holdTask = Task {
            try? await Task.sleep(for: .seconds(Self.holdDuration))
            guard !Task.isCancelled, pressStart != nil else { return }
            complete()
        }
    }

    private func pressEnded() {
        guard !isCompleted, let start = pressStart else { return }
        let held = Date.now.timeIntervalSince(start)
        // Lasciato proprio allo scadere: conta come fatto.
        guard held < Self.holdDuration else {
            complete()
            return
        }
        pressStart = nil
        holdTask?.cancel()

        haptic.cancel()
        withAnimation(.easeOut(duration: 0.5)) { progress = 0 }

        if held < 0.35 {
            withAnimation { showsHint = true }
            hintTask?.cancel()
            hintTask = Task {
                try? await Task.sleep(for: .seconds(2))
                guard !Task.isCancelled else { return }
                withAnimation { showsHint = false }
            }
        }
    }

    private func complete() {
        guard !isCompleted else { return }
        isCompleted = true
        pressStart = nil
        holdTask?.cancel()
        haptic.finish()
        withAnimation(.easeOut(duration: 0.2)) { progress = 1 }
        // Un attimo per vedere lo schermo acceso, poi la festa.
        Task {
            try? await Task.sleep(for: .milliseconds(reduceMotion ? 0 : 320))
            onComplete()
        }
    }
}

/// Il pulsante scuro con un buco morbido che si allarga dal dito, più l'ombra del contorno.
/// È un modificatore animabile: tutto quello che dipende da `progress` si ricalcola a ogni
/// fotogramma dell'animazione, compresa l'ombra che compare a metà e poi svanisce.
private struct MeltEffect: ViewModifier, Animatable {
    var progress: CGFloat
    let touch: CGPoint
    let size: CGSize

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    private let feather: CGFloat = 20

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: AppSpacing.cardRadius)
        // Distanza dal dito all'angolo più lontano: a fine corsa il buco copre tutto il pulsante.
        let farthest = [CGPoint.zero, CGPoint(x: size.width, y: 0), CGPoint(x: 0, y: size.height), CGPoint(x: size.width, y: size.height)]
            .map { hypot($0.x - touch.x, $0.y - touch.y) }
            .max() ?? size.width
        // Lineare: il buco si vede già nei primi istanti (con una potenza sopra 1 restava
        // quasi invisibile all'inizio, e la pressione sembrava in ritardo).
        let radius = progress * (farthest + feather * 2)
        let ghost = sin(.pi * min(max(progress, 0), 1))

        ZStack {
            // L'ombra: contorno e scritta appena accennati, visibili dove il pulsante non c'è più.
            shape
                .strokeBorder(AppColors.ink.opacity(0.22 * ghost), lineWidth: 1.5)
            content
                .foregroundStyle(AppColors.ink.opacity(0.35 * ghost))

            // Il pulsante vero, bucato.
            ZStack {
                AppColors.primaryButtonBackground
                content.foregroundStyle(AppColors.primaryButtonText)
            }
            .clipShape(shape)
            .mask {
                ZStack {
                    Rectangle()
                    Circle()
                        .frame(width: radius * 2, height: radius * 2)
                        .position(touch)
                        .blur(radius: feather)
                        .blendMode(.destinationOut)
                }
                .compositingGroup()
            }
            .opacity(progress >= 0.999 ? 0 : 1)
        }
    }
}

#Preview {
    @Previewable @State var progress: CGFloat = 0
    HoldToCompleteButton(title: "Fatto", progress: $progress, onComplete: {})
        .padding(28)
}
