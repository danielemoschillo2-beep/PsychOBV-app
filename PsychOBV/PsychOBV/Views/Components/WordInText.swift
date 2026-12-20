import SwiftUI

/// Disposizione a capo automatico che tratta ogni parola come un elemento a sé,
/// così ognuna può avere la propria animazione (in CSS era `display:flex;flex-wrap:wrap`).
struct FlowLayout: Layout {
    var horizontalSpacing: CGFloat = 13
    var verticalSpacing: CGFloat = 2

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var x: CGFloat = 0
        var y: CGFloat = 0
        var lineHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > 0 && x + size.width > maxWidth {
                x = 0
                y += lineHeight + verticalSpacing
                lineHeight = 0
            }
            x += size.width + horizontalSpacing
            lineHeight = max(lineHeight, size.height)
        }

        return CGSize(width: maxWidth == .infinity ? x : maxWidth, height: y + lineHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        var y = bounds.minY
        var lineHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > bounds.minX && x + size.width > bounds.maxX {
                x = bounds.minX
                y += lineHeight + verticalSpacing
                lineHeight = 0
            }
            subview.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + horizontalSpacing
            lineHeight = max(lineHeight, size.height)
        }
    }
}

/// `wordIn` del design system: le parole emergono una a una dal blur, stagger 130ms.
/// Non è un effetto macchina da scrivere carattere per carattere.
struct WordInText: View {
    let text: String
    var size: CGFloat = 44
    var stagger: Double = 0.13

    @State private var appeared = false
    @State private var width: CGFloat = 0
    @Environment(\.dynamicTypeSize) private var dynamicType
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Punteggiatura attaccata alla sua parola: una parola che comincia con una virgola
    /// finirebbe a inizio riga (vedi `TextFitter.display`).
    private var words: [String] {
        TextFitter.display(text).split(separator: " ").map(String.init)
    }

    /// La grandezza del design, abbassata solo se la parola più lunga non sta intera su una riga.
    private var fittedSize: CGFloat {
        TextFitter.sizeKeepingWordsWhole(
            TextFitter.display(text),
            style: .init(size: size, minimumSize: 24, weight: .medium, tracking: -2, relativeTo: .largeTitle),
            width: width, dynamicType: dynamicType
        )
    }

    var body: some View {
        let fitted = fittedSize
        FlowLayout(horizontalSpacing: 13, verticalSpacing: 2) {
            ForEach(Array(words.enumerated()), id: \.offset) { index, word in
                Text(word)
                    .font(.app(fitted, weight: .medium, relativeTo: .largeTitle))
                    .tracking(-2 * fitted / size)
                    .foregroundStyle(AppColors.ink)
                    .opacity(appeared ? 1 : 0)
                    .offset(y: appeared || reduceMotion ? 0 : 10)
                    .blur(radius: appeared || reduceMotion ? 0 : 7)
                    .animation(
                        .timingCurve(0.16, 0.84, 0.28, 1, duration: 0.85)
                        .delay(reduceMotion ? 0 : Double(index) * stagger),
                        value: appeared
                    )
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .onAppear { appeared = true }
    }
}
