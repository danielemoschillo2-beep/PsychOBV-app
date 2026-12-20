import SwiftUI
import UIKit
import CoreText

/// Calcola la grandezza giusta per un testo grande, come l'obiettivo nella Home.
///
/// Prima c'era solo `minimumScaleFactor`, che non basta: SwiftUI rimpicciolisce il testo solo
/// se **non entra in altezza**, ma una parola più larga della riga la spezza a metà prima
/// («preoccupa / zione»), e con lei la punteggiatura attaccata («compagnia / , con i»).
///
/// Le regole, in ordine:
/// 1. la parola più lunga (con la sua punteggiatura) sta **intera su una riga**;
/// 2. tutto il testo entra nello spazio;
/// 3. si parte dalla grandezza del design e si scende solo quanto serve;
/// 4. sotto una grandezza minima di lettura non si scende: il testo scorre nel suo spazio.
///
/// Prima di misurare, `display` sistema la punteggiatura così che una riga non cominci mai
/// con un punto, una virgola, un punto esclamativo o simili.
enum TextFitter {
    struct Style: Hashable {
        /// Grandezza del design, da cui si parte.
        var size: CGFloat
        /// Sotto questa non si scende: si scorre.
        var minimumSize: CGFloat
        var weight: Font.Weight = .regular
        /// Spaziatura fra le lettere **alla grandezza del design**: scala insieme al testo.
        var tracking: CGFloat = 0
        var relativeTo: Font.TextStyle = .body
    }

    struct Fit: Equatable {
        /// La grandezza da passare a `Font.app` (quella «di design»: Dynamic Type la scala poi).
        var size: CGFloat
        var tracking: CGFloat
        /// `true` se nemmeno alla grandezza minima entra: il testo va messo in uno scorrimento.
        var scrolls: Bool
    }

    // MARK: - Punteggiatura

    /// Il testo così come va mostrato.
    /// - spazi multipli e a capo → uno spazio (è un titolo, non un paragrafo);
    /// - niente spazio **prima** di `, . ; : ! ? … % » ) ] }` → «ciao !» diventa «ciao!»;
    /// - niente spazio **dopo** `« ( [ { ¿ ¡`;
    /// - un trattino fra due spazi resta attaccato alla parola prima (spazio che non va a capo),
    ///   così non apre mai una riga.
    static func display(_ text: String) -> String {
        var s = text.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
        s = s.replacingOccurrences(of: " +([,.;:!?…%»)\\]}])", with: "$1", options: .regularExpression)
        s = s.replacingOccurrences(of: "([«(\\[{¿¡]) +", with: "$1", options: .regularExpression)
        s = s.replacingOccurrences(of: " ([-–—]) ", with: "\u{00A0}$1 ", options: .regularExpression)
        return s.trimmingCharacters(in: .whitespaces)
    }

    // MARK: - Misura

    /// La grandezza più grande che rispetta le regole in `width` × `height`.
    static func fit(_ text: String, style: Style, width: CGFloat, height: CGFloat,
                    dynamicType: DynamicTypeSize) -> Fit {
        guard width > 1, height > 1, !text.isEmpty else {
            return Fit(size: style.size, tracking: style.tracking, scrolls: false)
        }
        let key = Key(text: text, style: style, width: width.rounded(), height: height.rounded(), dynamicType: dynamicType)
        if let cached = cache[key] { return cached }

        let words = text.split(whereSeparator: { $0 == " " }).map(String.init)
        let fits = { (size: CGFloat) -> Bool in
            let attributes = attributes(size: size, style: style, dynamicType: dynamicType)
            // Un po' di margine: SwiftUI e UIKit non misurano al millesimo nello stesso modo.
            let widest = words.map { ($0 as NSString).size(withAttributes: attributes).width }.max() ?? 0
            guard widest <= width * 0.97 else { return false }
            let bounds = (text as NSString).boundingRect(
                with: CGSize(width: width, height: .greatestFiniteMagnitude),
                options: [.usesLineFragmentOrigin, .usesFontLeading],
                attributes: attributes, context: nil
            )
            return ceil(bounds.height) * 1.06 <= height
        }

        var result: Fit
        if fits(style.size) {
            result = fitting(style.size, style)
        } else if !fits(style.minimumSize) {
            result = fitting(style.minimumSize, style)
            result.scrolls = true
        } else {
            // Ricerca per metà: la misura cresce con la grandezza, bastano pochi tentativi.
            var low = style.minimumSize, high = style.size
            while high - low > 0.5 {
                let mid = (low + high) / 2
                if fits(mid) { low = mid } else { high = mid }
            }
            result = fitting(low.rounded(.down), style)
        }

        if cache.count > 64 { cache.removeAll() }
        cache[key] = result
        return result
    }

    /// Solo la regola della parola intera, senza limiti di altezza (per il testo di 3c,
    /// che va a capo parola per parola).
    static func sizeKeepingWordsWhole(_ text: String, style: Style, width: CGFloat,
                                      dynamicType: DynamicTypeSize) -> CGFloat {
        fit(text, style: style, width: width, height: .greatestFiniteMagnitude, dynamicType: dynamicType).size
    }

    private static func fitting(_ size: CGFloat, _ style: Style) -> Fit {
        Fit(size: size, tracking: style.tracking * size / style.size, scrolls: false)
    }

    private struct Key: Hashable {
        let text: String
        let style: Style
        let width: CGFloat
        let height: CGFloat
        let dynamicType: DynamicTypeSize
    }

    /// La Home si ridisegna a ogni fotogramma mentre si tiene premuto «Fatto»: il calcolo
    /// va fatto una volta sola per testo e spazio, non a ogni fotogramma.
    private static var cache: [Key: Fit] = [:]

    private static func attributes(size: CGFloat, style: Style, dynamicType: DynamicTypeSize) -> [NSAttributedString.Key: Any] {
        let traits = UITraitCollection(preferredContentSizeCategory: UIContentSizeCategory(dynamicType))
        let scaled = UIFontMetrics(forTextStyle: style.relativeTo.uiKit).scaledValue(for: size, compatibleWith: traits)
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineBreakMode = .byWordWrapping
        paragraph.lineBreakStrategy = .standard   // come SwiftUI: evita l'ultima parola sola
        return [
            .font: uiFont(size: scaled, weight: style.weight),
            .kern: style.tracking * size / style.size,
            .paragraphStyle: paragraph,
        ]
    }

    /// Lo stesso carattere di `Font.app`, quello che finisce davvero sullo schermo.
    private static func uiFont(size: CGFloat, weight: Font.Weight) -> UIFont {
        // Il carattere che SwiftUI disegna davvero: `Font.custom("Outfit")` chiede «Outfit» a
        // Core Text, e finché i file di Outfit non sono nell'app Core Text risponde con un altro
        // (oggi Helvetica, non il carattere di sistema). Fino al 7 novembre 2026 qui si
        // misurava col carattere di sistema, più stretto: il calcolo contava una riga in meno di
        // quelle disegnate e un obiettivo lungo, centrato, sbordava fino alla pillola (Daniele,
        // sul telefono). Chiedendo lo stesso nome si misura lo stesso carattere, con o senza Outfit.
        // Il peso: se la famiglia ce l'ha, quello; se no SwiftUI resta sul normale (misurato:
        // Helvetica non ha il medio, e il medio chiesto a UIKit sarebbe diventato grassetto).
        let resolved = CTFontCreateWithName("Outfit" as CFString, size, nil) as UIFont
        let wanted = weight.uiKit
        let weighted = UIFont(descriptor: UIFontDescriptor(fontAttributes: [
            .family: resolved.familyName,
            .traits: [UIFontDescriptor.TraitKey.weight: wanted],
        ]), size: size)
        let traits = weighted.fontDescriptor.object(forKey: .traits) as? [UIFontDescriptor.TraitKey: Any]
        let got = (traits?[.weight] as? NSNumber).map { CGFloat($0.doubleValue) } ?? 0
        return abs(got - wanted.rawValue) < 0.1 ? weighted : resolved
    }
}

/// Un testo grande con un'intestazione sopra («OBIETTIVO DI OGGI») e, se serve, una riga
/// sotto, centrato in verticale nello spazio che gli resta. La grandezza la sceglie
/// `TextFitter`; se il testo è troppo lungo anche alla grandezza minima, scorre.
struct FittingText<Header: View, Footer: View>: View {
    let text: String
    let style: TextFitter.Style
    var spacing: CGFloat = 18
    var color: Color = AppColors.ink
    @ViewBuilder var header: () -> Header
    @ViewBuilder var footer: () -> Footer

    @Environment(\.dynamicTypeSize) private var dynamicType
    @State private var region: CGSize = .zero
    @State private var headerHeight: CGFloat = 0
    @State private var footerHeight: CGFloat = 0

    var body: some View {
        let shown = TextFitter.display(text)
        let fit = TextFitter.fit(
            shown, style: style,
            width: region.width,
            height: region.height - headerHeight - spacing - (footerHeight > 0 ? footerHeight + spacing : 0),
            dynamicType: dynamicType
        )

        Color.clear
            .onGeometryChange(for: CGSize.self) { $0.size } action: { region = $0 }
            .overlay(alignment: .leading) {
                VStack(alignment: .leading, spacing: spacing) {
                    header()
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { headerHeight = $0 }

                    if fit.scrolls {
                        ScrollView(showsIndicators: false) {
                            label(shown, fit)
                                .padding(.top, 14)
                                .padding(.bottom, 40)
                        }
                        // Sopra e sotto il testo sfuma invece di essere tagliato: si capisce che
                        // continua. I margini tengono la prima e l'ultima riga fuori dalla sfumatura.
                        .mask {
                            LinearGradient(stops: [.init(color: .clear, location: 0),
                                                   .init(color: .black, location: 0.05),
                                                   .init(color: .black, location: 0.82),
                                                   .init(color: .clear, location: 1)],
                                           startPoint: .top, endPoint: .bottom)
                        }
                    } else {
                        label(shown, fit)
                    }

                    footer()
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { footerHeight = $0 }
                }
                .frame(maxWidth: .infinity, maxHeight: fit.scrolls ? .infinity : nil, alignment: .leading)
            }
    }

    private func label(_ shown: String, _ fit: TextFitter.Fit) -> some View {
        Text(shown)
            .font(.app(fit.size, weight: style.weight, relativeTo: style.relativeTo))
            .tracking(fit.tracking)
            .lineSpacing(0)
            .foregroundStyle(color)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

extension FittingText where Footer == EmptyView {
    init(text: String, style: TextFitter.Style, spacing: CGFloat = 18, color: Color = AppColors.ink,
         @ViewBuilder header: @escaping () -> Header) {
        self.init(text: text, style: style, spacing: spacing, color: color, header: header, footer: { EmptyView() })
    }
}

// MARK: - Da SwiftUI a UIKit

private extension Font.TextStyle {
    var uiKit: UIFont.TextStyle {
        switch self {
        case .largeTitle: .largeTitle
        case .title: .title1
        case .title2: .title2
        case .title3: .title3
        case .headline: .headline
        case .subheadline: .subheadline
        case .callout: .callout
        case .footnote: .footnote
        case .caption: .caption1
        case .caption2: .caption2
        default: .body
        }
    }
}

private extension Font.Weight {
    var uiKit: UIFont.Weight {
        switch self {
        case .ultraLight: .ultraLight
        case .thin: .thin
        case .light: .light
        case .medium: .medium
        case .semibold: .semibold
        case .bold: .bold
        case .heavy: .heavy
        case .black: .black
        default: .regular
        }
    }
}
