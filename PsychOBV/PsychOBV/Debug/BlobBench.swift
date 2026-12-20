#if DEBUG
import SwiftUI
import UIKit

/// Il banco di prova delle macchie (11 novembre 2026): compone lo sfondo di tanti giorni di fila,
/// per ogni umore, schermata e tema, e scrive le composizioni in `Documents/banco-macchie.json`.
/// Non disegna niente: serve a contare, fuori dall'app, quanto cambia lo sfondo da un giorno
/// all'altro e dove finiscono le macchie. `-debugBlobBench YES`.
///
/// Usa `BlobComposer.compose` così com'è: quello che si conta è quello che la persona vede.
enum BlobBench {
    static let days = 240
    static let fileName = "banco-macchie.json"

    struct Entry: Encodable {
        let dark: Bool
        let screen: String
        let mood: String
        let day: Int
        let blobs: [Blob]
    }

    struct Blob: Encodable {
        let x: Double, y: Double, w: Double, h: Double
        let opacity: Double, blur: Double
        let color: String
    }

    static func run() -> [Entry] {
        let calendar = Calendar.current
        let start = MorningMemoryBench.today
        let screens: [(String, BlobComposer.Screen)] = [("home", .home), ("transition", .transition), ("evening", .evening)]
        let moods: [(String, MoodColor)] = [("leggero", .leggero), ("nonSaprei", .nonSaprei), ("pesante", .pesante), ("pieno", .pieno)]
        var entries: [Entry] = []
        for dark in [false, true] {
            for (screenName, screen) in screens {
                for (moodName, mood) in moods {
                    for offset in 0..<days {
                        guard let day = calendar.date(byAdding: .day, value: offset, to: start) else { continue }
                        // Il cursore a metà: l'intensità non entra nel conto, solo posti e forme.
                        let blobs = BlobComposer.compose(mood: mood, valence: mood == .pieno ? nil : 0.5,
                                                         screen: screen, dark: dark, day: day)
                        entries.append(Entry(dark: dark, screen: screenName, mood: moodName, day: offset,
                                             blobs: blobs.map { describe($0) }))
                    }
                }
            }
        }
        return entries
    }

    private static func describe(_ blob: RelativeBlob) -> Blob {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(blob.color).getRed(&r, green: &g, blue: &b, alpha: &a)
        let hex = String(format: "%02X%02X%02X", Int((r * 255).rounded()), Int((g * 255).rounded()), Int((b * 255).rounded()))
        return Blob(x: Double(blob.x), y: Double(blob.y), w: Double(blob.width), h: Double(blob.height),
                    opacity: blob.opacity, blur: Double(blob.blur), color: hex)
    }

    static func write() {
        guard let folder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first,
              let data = try? JSONEncoder().encode(run()) else { return }
        try? data.write(to: folder.appendingPathComponent(fileName))
    }
}
#endif
