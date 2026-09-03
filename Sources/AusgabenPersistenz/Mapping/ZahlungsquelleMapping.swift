import AusgabenDomain
import Foundation

/// Liest eine `Zahlungsquelle` aus ihrer SwiftData-Abbildung.
func domaene(_ sd: SDZahlungsquelle) throws -> Zahlungsquelle {
    try Zahlungsquelle(
        metadaten: try leseMetadaten(sd),
        name: sd.name,
        symbol: sd.symbol,
        sortierung: sd.sortierung,
        istStandard: sd.istStandard,
        archiviert: sd.archiviert
    )
}

/// Schreibt die Fachfelder von `zahlungsquelle` in `sd`.
func schreibeFachfelder(_ sd: SDZahlungsquelle, _ zahlungsquelle: Zahlungsquelle) {
    sd.name = zahlungsquelle.name
    sd.symbol = zahlungsquelle.symbol
    sd.sortierung = zahlungsquelle.sortierung
    sd.istStandard = zahlungsquelle.istStandard
    sd.archiviert = zahlungsquelle.archiviert
}
