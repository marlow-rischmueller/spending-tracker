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
///
/// `istStandard` wird dabei wortgetreu übernommen – das braucht der Import, der fremde Fassungen
/// unverändert einspielt und die Einzigkeit erst anschließend über
/// `standardMarkierungenNormalisieren(heute:)` herstellt. `ZahlungsquelleRepository.speichern(...)`
/// überschreibt den Wert danach bewusst wieder mit dem gespeicherten (E-10, I-5).
func schreibeFachfelder(_ sd: SDZahlungsquelle, _ zahlungsquelle: Zahlungsquelle) {
    sd.name = zahlungsquelle.name
    sd.symbol = zahlungsquelle.symbol
    sd.sortierung = zahlungsquelle.sortierung
    sd.istStandard = zahlungsquelle.istStandard
    sd.archiviert = zahlungsquelle.archiviert
}
