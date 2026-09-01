import Foundation

/// Prozentualer Vergleich der Gesamtsumme eines Zeitraums gegenüber der K11-Vorperiode (F-17).
///
/// Reine, UI-adjacente Formatierungslogik (kein Fachlogik-Aggregat wie `Auswertung.swift`) – analog
/// `Ladekoordinator` gehört sie nicht in `AusgabenDomain`, ist aber unabhängig von SwiftUI testbar
/// (`AusgabenTests`). `.keineVergleichsdaten` deckt P9-Akzeptanzmatrix Invariante 11: Eine Vorperiode
/// ohne Ausgaben (Summe 0) berechnet **keinen** Prozentwert – weder eine Division durch null noch ein
/// irreführender 100-%/∞-Wert.
enum Vergleichswert: Equatable {
    /// `anteil` ist ein Bruchteil (z. B. `0.123` für „+12,3 %“), keine bereits mit 100 multiplizierte
    /// Prozentzahl – passend zum Eingabeformat von `FloatingPointFormatStyle.Percent`.
    case veraenderung(anteil: Double)
    case keineVergleichsdaten

    static func berechnen(aktuellCent: Int64, vorperiodeCent: Int64) -> Vergleichswert {
        guard vorperiodeCent != 0 else { return .keineVergleichsdaten }
        let anteil = Double(aktuellCent - vorperiodeCent) / Double(vorperiodeCent)
        return .veraenderung(anteil: anteil)
    }

    private static let deutscheLocale = Locale(identifier: "de_DE")

    private static let prozentFormat =
        FloatingPointFormatStyle<Double>.Percent(locale: deutscheLocale)
        .sign(strategy: .always(includingZero: false))
        .precision(.fractionLength(1))

    var formatiertFuerAnzeige: String {
        switch self {
        case .veraenderung(let anteil):
            return anteil.formatted(Self.prozentFormat)
        case .keineVergleichsdaten:
            return String(localized: "uebersicht.vergleich.keine_daten")
        }
    }
}
