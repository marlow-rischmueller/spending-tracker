import Foundation

/// Das Ergebnis eines Vergleichs zweier `Aenderungskennung`en derselben Entität (ADR-009 §4.5).
public enum Vorrang: Equatable, Sendable {
    /// Die eingehende Fassung hat die höhere Revision und gewinnt.
    case eingehend
    /// Die lokale Fassung hat die höhere Revision und gewinnt.
    case lokal
    /// Gleiche Revision, gleiche `geraeteID` – dieselbe Änderung, kein Konflikt.
    case gleich
    /// Gleiche Revision, unterschiedliche `geraeteID` – echte parallele Änderung.
    case konflikt
}

/// Wortgetreue Umsetzung der ADR-009-§4.5-Vergleichstabelle, ausschließlich auf `Aenderungskennung`
/// operierend (typunabhängig, daher sowohl für Stammdaten-Fassungen als auch für `AusgabeFassung`
/// wiederverwendbar).
public func vorrang(lokal: Aenderungskennung, eingehend: Aenderungskennung) -> Vorrang {
    guard lokal.revision == eingehend.revision else {
        return lokal.revision > eingehend.revision ? .lokal : .eingehend
    }
    return lokal.geraeteID == eingehend.geraeteID ? .gleich : .konflikt
}
