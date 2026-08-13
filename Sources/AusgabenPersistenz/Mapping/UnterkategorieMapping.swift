import AusgabenDomain
import Foundation

/// Liest eine `Unterkategorie` aus ihrer SwiftData-Abbildung. Siehe `domaene(_ sd: SDKategorie)`
/// zur Begründung, warum das werfen kann.
func domaene(_ sd: SDUnterkategorie) throws -> Unterkategorie {
    try Unterkategorie(
        metadaten: try leseMetadaten(sd),
        elternKategorieID: sd.elternKategorieID,
        name: sd.name,
        symbol: sd.symbol,
        farbe: sd.farbe,
        sortierung: sd.sortierung,
        archiviert: sd.archiviert
    )
}

/// Schreibt die Fachfelder von `unterkategorie` in `sd`. `elternKategorieID` ist laut
/// `Unterkategorie`-Dokumentation unveränderlich – wird hier dennoch mitgeschrieben, weil dieselbe
/// Funktion auch für die Neuanlage verwendet wird, bei der `sd.elternKategorieID` noch den
/// Modell-Vorgabewert trägt.
func schreibeFachfelder(_ sd: SDUnterkategorie, _ unterkategorie: Unterkategorie) {
    sd.elternKategorieID = unterkategorie.elternKategorieID
    sd.name = unterkategorie.name
    sd.symbol = unterkategorie.symbol
    sd.farbe = unterkategorie.farbe
    sd.sortierung = unterkategorie.sortierung
    sd.archiviert = unterkategorie.archiviert
}
