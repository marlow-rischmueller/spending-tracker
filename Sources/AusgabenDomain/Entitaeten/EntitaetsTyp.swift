import Foundation

/// Die fünf Entitätstypen des Datenmodells (Kapitel 5), als vollständige Aufzählung für die
/// `Grabstein`-Typisierung.
///
/// P6 erzeugt ausschließlich `.ausgabe`-Grabsteine (Akzeptanzmatrix-Entscheidung 1: „Grabsteine
/// existieren in P6 ausschließlich für `Ausgabe`. Keine Grabsteine für Stammdaten."). Das Feld
/// existiert dennoch als vollständige Aufzählung, weil ein Grabstein laut ADR-009 §4.7 diese Angabe
/// strukturell trägt und ein künftiges P13 sie lesen können muss, ohne den Typ zu ändern.
public enum EntitaetsTyp: String, Equatable, Hashable, Sendable, Codable, CaseIterable {
    case kategorie
    case unterkategorie
    case haendler
    case zahlungsquelle
    case ausgabe
}
