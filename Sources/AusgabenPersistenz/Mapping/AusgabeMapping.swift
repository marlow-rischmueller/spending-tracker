import AusgabenDomain
import Foundation

/// Fehler bei der Abbildung einer `SDAusgabe`-Zeile auf `Ausgabe`. Beide Fälle deuten auf eine
/// beschädigte Datenbank oder eine fehlerhafte künftige Migration hin – die Repository-Schicht kann
/// über die bekannten Schreibpfade nie einen unbekannten Rohwert erzeugen.
enum AusgabeMappingFehler: Error, Equatable, Sendable {
    case unbekannteHerkunft(String)
    case unbekannteWaehrung(String)
}

/// Spiegelbild der (privaten) `Ausgabe.CodingKeys` – dient ausschließlich als Encodable-Brücke zu
/// `Ausgabe.init(from:)` (siehe unten).
private struct AusgabeRohdaten: Encodable {
    let metadaten: EntitaetsMetadaten
    let betrag: Geldbetrag
    let datum: Kalendertag
    let kategorieID: UUID
    let unterkategorieID: UUID?
    let haendlerID: UUID?
    let zahlungsquelleID: UUID?
    let notiz: String?
    let herkunft: Herkunft
    let geloeschtAm: Kalendertag?
}

/// Liest eine `Ausgabe` aus ihrer SwiftData-Abbildung.
///
/// `Ausgabe` hat bewusst keinen öffentlichen, nicht validierenden Initialisierer: Der validierende
/// Initialisierer lehnt ein Datum in der Zukunft ab (F-02) – eine Prüfung, die laut K10 ausdrücklich
/// **nicht rückwirkend für Bestandsdaten** gelten darf („Erzeugte Ausgaben werden nie automatisch
/// entfernt … die Regel ‚kein Zukunftsdatum‘ gilt für Benutzereingaben, nicht rückwirkend für
/// Bestandsdaten"). `Ausgabe.init(from decoder:)` verwendet intern bereits den nicht validierenden
/// Pfad (siehe `Ausgabe.swift`), deshalb wird er hier über einen In-Prozess-JSON-Rundlauf
/// wiederverwendet, statt die Zukunftsprüfung zu duplizieren oder – schlimmer – sie versehentlich auf
/// alte Bestandsdaten anzuwenden. Derselbe Kunstgriff (eine zur Kodierungsform spiegelbildliche
/// `Encodable`-Hilfsstruktur) verwenden bereits die Codable-Ablehnungstests in
/// `AusgabenDomainTests` (siehe `docs/testing/README.md`).
func domaene(_ sd: SDAusgabe) throws -> Ausgabe {
    guard sd.waehrungscode == Geldbetrag.waehrung else {
        throw AusgabeMappingFehler.unbekannteWaehrung(sd.waehrungscode)
    }
    let herkunft: Herkunft
    switch sd.herkunft {
    case "manuell": herkunft = .manuell
    case "wiederkehrend": herkunft = .wiederkehrend
    default: throw AusgabeMappingFehler.unbekannteHerkunft(sd.herkunft)
    }
    let rohdaten = AusgabeRohdaten(
        metadaten: try leseMetadaten(sd),
        betrag: try Geldbetrag(cent: sd.betragCent),
        datum: try Kalendertag(ausUTCDatum: sd.datum),
        kategorieID: sd.kategorieID,
        unterkategorieID: sd.unterkategorieID,
        haendlerID: sd.haendlerID,
        zahlungsquelleID: sd.zahlungsquelleID,
        notiz: sd.notiz,
        herkunft: herkunft,
        geloeschtAm: try sd.geloeschtAm.map { try Kalendertag(ausUTCDatum: $0) }
    )
    let kodiert = try JSONEncoder().encode(rohdaten)
    return try JSONDecoder().decode(Ausgabe.self, from: kodiert)
}

/// Schreibt die Fachfelder von `ausgabe` in `sd`. Die persistierte Roh-Zeichenkette für `herkunft`
/// wird bewusst manuell statt über `Herkunft`s `Codable`-Konformität abgeleitet: Das hält das
/// gespeicherte Format unabhängig von einer künftigen Änderung der (nur für den In-Prozess-Rundlauf
/// in `domaene(_ sd:)` gedachten) synthetisierten Codable-Kodierung stabil.
func schreibeFachfelder(_ sd: SDAusgabe, _ ausgabe: Ausgabe) {
    sd.betragCent = ausgabe.betrag.cent
    sd.waehrungscode = Geldbetrag.waehrung
    sd.datum = ausgabe.datum.alsUTCDatum()
    sd.kategorieID = ausgabe.kategorieID
    sd.unterkategorieID = ausgabe.unterkategorieID
    sd.haendlerID = ausgabe.haendlerID
    sd.zahlungsquelleID = ausgabe.zahlungsquelleID
    sd.notiz = ausgabe.notiz
    switch ausgabe.herkunft {
    case .manuell: sd.herkunft = "manuell"
    case .wiederkehrend: sd.herkunft = "wiederkehrend"
    }
    sd.geloeschtAm = ausgabe.geloeschtAm?.alsUTCDatum()
}
