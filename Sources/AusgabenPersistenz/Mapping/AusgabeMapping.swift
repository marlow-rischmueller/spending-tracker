import AusgabenDomain
import Foundation

/// Fehler bei der Abbildung einer `SDAusgabe`-Zeile auf `Ausgabe`. Beide Fälle deuten auf eine
/// beschädigte Datenbank oder eine fehlerhafte künftige Migration hin – die Repository-Schicht kann
/// über die bekannten Schreibpfade nie einen unbekannten Rohwert erzeugen.
enum AusgabeMappingFehler: Error, Equatable, Sendable {
    case unbekannteHerkunft(String)
    case unbekannteWaehrung(String)
}

/// Liest eine `Ausgabe` aus ihrer SwiftData-Abbildung.
///
/// `Ausgabe` hat bewusst keinen öffentlichen, validierenden Initialisierer, der ein Datum in der
/// Zukunft zulässt: Die Zukunftsprüfung (F-02) darf laut K10 ausdrücklich **nicht rückwirkend für
/// Bestandsdaten** gelten („Erzeugte Ausgaben werden nie automatisch entfernt … die Regel ‚kein
/// Zukunftsdatum‘ gilt für Benutzereingaben, nicht rückwirkend für Bestandsdaten"). `Ausgabe
/// .ausBestandsdaten(...)` ist genau für diesen Fall vorgesehen – dieselbe K10-Ausnahme, die
/// `Ausgabe.init(from: Decoder)` für den JSON-Import-/Sicherungspfad nutzt, hier als direkte,
/// JSON-freie Alternative (P9, K14-Nachbesserung: ein voller JSON-Encode-/Decode-Rundlauf je Zeile
/// maß bei mehreren tausend Treffern – Auswertungsaggregat über ein Kalenderjahr auf dem
/// 25.000-Ausgaben-Referenzbestand – einen spürbaren Anteil der Gesamtzeit, siehe
/// `AuswertungsPerformanceTests`).
func domaene(_ sd: SDAusgabe) throws -> Ausgabe {
    try rohdaten(sd).alsAusgabe()
}

/// Bildet mehrere Zeilen ab. Keine eigene Bündelungslogik nötig – anders als beim vormaligen
/// JSON-Rundlauf hat `ausBestandsdaten(...)` keinen Aufruf-Fixkosten-Anteil, den ein Bündeln in einen
/// einzigen Aufruf amortisieren könnte.
func domaene(_ zeilen: [SDAusgabe]) throws -> [Ausgabe] {
    try zeilen.map(domaene)
}

/// Zwischenform der Fachfelder einer Zeile, bereits mit geprüfter Währung/Herkunft – Eingabe für
/// `alsAusgabe()`. Kein `Encodable` mehr nötig (kein JSON-Rundlauf, siehe oben).
private struct AusgabeRohdaten {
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

    func alsAusgabe() -> Ausgabe {
        Ausgabe.ausBestandsdaten(
            metadaten: metadaten,
            betrag: betrag,
            datum: datum,
            kategorieID: kategorieID,
            unterkategorieID: unterkategorieID,
            haendlerID: haendlerID,
            zahlungsquelleID: zahlungsquelleID,
            notiz: notiz,
            herkunft: herkunft,
            geloeschtAm: geloeschtAm
        )
    }
}

private func rohdaten(_ sd: SDAusgabe) throws -> AusgabeRohdaten {
    guard sd.waehrungscode == Geldbetrag.waehrung else {
        throw AusgabeMappingFehler.unbekannteWaehrung(sd.waehrungscode)
    }
    let herkunft: Herkunft
    switch sd.herkunft {
    case "manuell": herkunft = .manuell
    case "wiederkehrend": herkunft = .wiederkehrend
    default: throw AusgabeMappingFehler.unbekannteHerkunft(sd.herkunft)
    }
    return AusgabeRohdaten(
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
