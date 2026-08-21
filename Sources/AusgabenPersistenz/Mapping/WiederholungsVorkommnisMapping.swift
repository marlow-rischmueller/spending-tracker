import AusgabenDomain
import Foundation

/// Fehler bei der Abbildung einer `SDWiederholungsVorkommnis`-Zeile, wenn der gespeicherte
/// `status`-Rohwert unbekannt ist. Deutet auf eine beschädigte Datenbank oder eine fehlerhafte
/// künftige Migration hin – die Repository-Schicht kann über die bekannten Schreibpfade nie einen
/// unbekannten Rohwert erzeugen.
enum WiederholungsVorkommnisMappingFehler: Error, Equatable, Sendable {
    case unbekannterStatus(String)
}

/// Liest ein `WiederholungsVorkommnis` aus seiner SwiftData-Abbildung.
func domaene(_ sd: SDWiederholungsVorkommnis) throws -> WiederholungsVorkommnis {
    let status: WiederholungsVorkommnisStatus
    switch sd.status {
    case "erzeugt": status = .erzeugt
    case "uebersprungen": status = .uebersprungen
    default: throw WiederholungsVorkommnisMappingFehler.unbekannterStatus(sd.status)
    }
    return try WiederholungsVorkommnis(
        metadaten: try leseMetadaten(sd),
        serieID: sd.serieID,
        faelligkeitsdatum: try Kalendertag(ausUTCDatum: sd.faelligkeitsdatum),
        status: status,
        erzeugendeVersionID: sd.erzeugendeVersionID,
        ausgabeID: sd.ausgabeID,
        istAusnahme: sd.istAusnahme
    )
}

/// Schreibt die Fachfelder von `vorkommnis` in `sd`.
func schreibeFachfelder(_ sd: SDWiederholungsVorkommnis, _ vorkommnis: WiederholungsVorkommnis) {
    sd.serieID = vorkommnis.serieID
    sd.faelligkeitsdatum = vorkommnis.faelligkeitsdatum.alsUTCDatum()
    switch vorkommnis.status {
    case .erzeugt: sd.status = "erzeugt"
    case .uebersprungen: sd.status = "uebersprungen"
    }
    sd.erzeugendeVersionID = vorkommnis.erzeugendeVersionID
    sd.ausgabeID = vorkommnis.ausgabeID
    sd.istAusnahme = vorkommnis.istAusnahme
}
