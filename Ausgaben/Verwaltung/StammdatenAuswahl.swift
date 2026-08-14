import SwiftUI

/// Kuratierte Auswahllisten für Symbol und Farbe beim Anlegen/Bearbeiten von Kategorien,
/// Unterkategorien und Zahlungsquellen (F-06, F-08: „mit Symbol und Farbe gestaltbar").
///
/// Bewusst eine feste, kleine Auswahl statt eines vollständigen SF-Symbols-/Farbwählers: Für eine
/// private Ausgaben-App reicht eine überschaubare, konsistente Palette; ein freier Systempicker wäre
/// für den MVP-Umfang unverhältnismäßig.
enum StammdatenAuswahl {
    static let symbole = [
        "cart", "fork.knife", "house", "car", "cross.case", "gamecontroller", "bag", "repeat",
        "ellipsis.circle", "creditcard", "banknote", "wallet.pass", "gift", "airplane", "book",
        "pawprint", "heart", "star", "tag", "wrench.and.screwdriver",
    ]

    static let farben: [(name: String, hex: String)] = [
        ("Rot", "#FF3B30"),
        ("Orange", "#FF9500"),
        ("Gelb", "#FFCC00"),
        ("Grün", "#34C759"),
        ("Mint", "#00C7BE"),
        ("Blau", "#007AFF"),
        ("Indigo", "#5856D6"),
        ("Lila", "#AF52DE"),
        ("Pink", "#FF2D55"),
        ("Grau", "#8E8E93"),
    ]

    /// Wandelt einen gespeicherten Hex-Farbwert (`Kategorie.farbe`/`Unterkategorie.farbe`) in eine
    /// darstellbare `Color`. Liefert `nil` für einen fehlenden oder nicht erkannten Wert – Farbe ist
    /// laut Produktspezifikation nie alleiniger Bedeutungsträger, ein Fehlschlag hier verstecken zu
    /// müssen wäre daher kein Datenverlust.
    static func farbe(fuerHex hex: String?) -> Color? {
        guard let hex, hex.hasPrefix("#"), hex.count == 7 else { return nil }
        guard let wert = UInt32(hex.dropFirst(), radix: 16) else { return nil }
        return Color(
            red: Double((wert >> 16) & 0xFF) / 255,
            green: Double((wert >> 8) & 0xFF) / 255,
            blue: Double(wert & 0xFF) / 255
        )
    }
}
