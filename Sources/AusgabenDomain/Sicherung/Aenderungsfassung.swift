import Foundation

/// Eine vergleichbare Fassung einer Entität für den Merge-Import (ADR-009 §4.5, P6).
///
/// Gemeinsames Protokoll für `Kategorie`, `Unterkategorie`, `Haendler`, `Zahlungsquelle` (jeweils über
/// `metadaten`) sowie `Grabstein` (direkt) und `AusgabeFassung` (Summentyp für die Ausgabe/Grabstein-
/// Sonderbehandlung, ADR-009 §4.7/§4.8). `Zusammenfuehrung.zusammenfuehren(...)` operiert generisch
/// über diesem Protokoll – eine einzige Vergleichsfunktion für alle fünf Vergleichsläufe (vier
/// Stammdatentypen + `AusgabeFassung`) statt fünffacher Wiederholung derselben Logik.
///
/// `Equatable`, damit ein Datenfehler (gleiche `revision`+`geraeteID`, aber abweichender Inhalt –
/// ADR-009 §4.5, letzter Absatz) erkennbar bleibt: Bei gleichem `Vorrang.gleich` prüft
/// `Zusammenfuehrung.zusammenfuehren(...)` zusätzlich `lokal == eingehend`, um diesen Fall von einer
/// echten, unveränderten Übereinstimmung zu unterscheiden.
public protocol Aenderungsfassung: Equatable, Sendable {
    var id: UUID { get }
    var aenderungskennung: Aenderungskennung { get }
}

extension Kategorie: Aenderungsfassung {
    public var id: UUID { metadaten.id }
    public var aenderungskennung: Aenderungskennung { metadaten.aenderungskennung }
}

extension Unterkategorie: Aenderungsfassung {
    public var id: UUID { metadaten.id }
    public var aenderungskennung: Aenderungskennung { metadaten.aenderungskennung }
}

extension Haendler: Aenderungsfassung {
    public var id: UUID { metadaten.id }
    public var aenderungskennung: Aenderungskennung { metadaten.aenderungskennung }
}

extension Zahlungsquelle: Aenderungsfassung {
    public var id: UUID { metadaten.id }
    public var aenderungskennung: Aenderungskennung { metadaten.aenderungskennung }
}

extension Grabstein: Aenderungsfassung {}
