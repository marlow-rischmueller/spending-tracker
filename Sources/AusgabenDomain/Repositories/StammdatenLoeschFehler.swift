import Foundation

/// Fehler beim Löschen von Stammdaten (Kategorie, Unterkategorie, Haendler, Zahlungsquelle).
///
/// Gemeinsam für alle vier Typen, weil die Regel identisch ist (Kleinere Präzisierungen im
/// Spezifikations-Review): „Kategorien, Unterkategorien und Zahlungsquellen sind nur löschbar, solange
/// kein einziger Verweis existiert; sonst ausschließlich archivierbar." Für `Haendler` gilt dieselbe
/// Regel entsprechend F-08/Kapitel 5 (archiviert statt gelöscht, solange Historie existiert).
public enum StammdatenLoeschFehler: Error, Equatable, Sendable {
    /// Es existiert noch mindestens eine (auch gelöschte/archivierte) Ausgabe oder – bei `Kategorie`
    /// – Unterkategorie, die auf diesen Datensatz verweist.
    case nochReferenziert
}

extension StammdatenLoeschFehler: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .nochReferenziert:
            return
                "Dieser Eintrag wird noch von vorhandenen Ausgaben verwendet und kann daher nicht gelöscht werden. Archivieren Sie ihn stattdessen."
        }
    }
}
