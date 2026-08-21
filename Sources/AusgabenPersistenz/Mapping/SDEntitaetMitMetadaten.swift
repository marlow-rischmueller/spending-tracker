import AusgabenDomain
import Foundation

/// Gemeinsames Protokoll für alle SwiftData-Modelle, die die fünf Metadatenfelder aus
/// `EntitaetsMetadaten`/`Aenderungskennung` tragen (alle außer `SDInstallationszustand`, der keine
/// eigenen Metadaten hat).
///
/// Erlaubt eine einzige generische Lese-/Schreibfunktion für Metadaten (`leseMetadaten`,
/// `schreibeMetadaten`) statt fünffacher Wiederholung derselben fünf Zuweisungen je Entitätstyp.
protocol SDEntitaetMitMetadaten: AnyObject {
    var id: UUID { get set }
    var erstelltAm: Date { get set }
    var geaendertAm: Date { get set }
    var revision: Int64 { get set }
    var geraeteID: UUID { get set }
}

extension SDKategorie: SDEntitaetMitMetadaten {}
extension SDUnterkategorie: SDEntitaetMitMetadaten {}
extension SDHaendler: SDEntitaetMitMetadaten {}
extension SDZahlungsquelle: SDEntitaetMitMetadaten {}
extension SDAusgabe: SDEntitaetMitMetadaten {}
extension SDWiederholungsSerie: SDEntitaetMitMetadaten {}
extension SDWiederholungsRegelVersion: SDEntitaetMitMetadaten {}
extension SDWiederholungsVorkommnis: SDEntitaetMitMetadaten {}
extension SDWiederholungspause: SDEntitaetMitMetadaten {}

/// Liest die gemeinsamen Metadaten eines SwiftData-Modells als `EntitaetsMetadaten`.
///
/// - Throws: `KalendertagFehler`, falls sich aus `erstelltAm`/`geaendertAm` kein gültiges
///   Kalenderdatum extrahieren lässt (praktisch nur bei einem Jahr außerhalb 1...9999 relevant –
///   `Kalendertag(ausUTCDatum:)` liest ausschließlich Jahr/Monat/Tag über den UTC-Kalender und
///   verwirft eine etwaige Uhrzeit stillschweigend, statt bei Abweichung von exakter Mitternacht zu
///   werfen), oder `EntitaetsMetadatenFehler`, falls `geaendertAm` vor `erstelltAm` liegt – beides
///   deutet auf eine beschädigte oder manuell manipulierte Datenbankzeile hin, nicht auf einen
///   regulären Anwendungsfall.
func leseMetadaten(_ sd: some SDEntitaetMitMetadaten) throws -> EntitaetsMetadaten {
    try EntitaetsMetadaten(
        id: sd.id,
        erstelltAm: try Kalendertag(ausUTCDatum: sd.erstelltAm),
        geaendertAm: try Kalendertag(ausUTCDatum: sd.geaendertAm),
        aenderungskennung: Aenderungskennung(revision: sd.revision, geraeteID: sd.geraeteID)
    )
}

/// Schreibt `metadaten` vollständig in die gemeinsamen Felder eines SwiftData-Modells.
func schreibeMetadaten(_ sd: some SDEntitaetMitMetadaten, _ metadaten: EntitaetsMetadaten) {
    sd.id = metadaten.id
    sd.erstelltAm = metadaten.erstelltAm.alsUTCDatum()
    sd.geaendertAm = metadaten.geaendertAm.alsUTCDatum()
    sd.revision = metadaten.aenderungskennung.revision
    sd.geraeteID = metadaten.aenderungskennung.geraeteID
}
