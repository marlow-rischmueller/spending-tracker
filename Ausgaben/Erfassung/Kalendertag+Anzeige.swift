import AusgabenDomain
import Foundation

extension Kalendertag {
    /// Deutsches Datumsformat für die Oberfläche, z. B. „14.08.2026“.
    ///
    /// Formatiert ausdrücklich mit fest verdrahteter UTC-Zeitzone statt der Systemzeitzone: `alsUTCDatum()`
    /// liegt auf UTC-Mitternacht (ADR-006); eine Formatierung mit der lokalen Zeitzone könnte den
    /// angezeigten Tag in Zeitzonen westlich von UTC um einen Tag nach vorne verschieben.
    func formatiertFuerAnzeige() -> String {
        alsUTCDatum().formatted(Self.anzeigeFormat)
    }

    private static let anzeigeFormat: Date.FormatStyle = {
        Date.FormatStyle(locale: Locale(identifier: "de_DE"), timeZone: TimeZone(identifier: "UTC") ?? .gmt)
            .day(.twoDigits)
            .month(.twoDigits)
            .year()
    }()
}
