import Foundation

/// Fehler beim Löschen von Stammdaten (Kategorie, Unterkategorie, Haendler, Zahlungsquelle).
///
/// Gemeinsam für alle vier Typen, weil die Regel identisch ist (Kleinere Präzisierungen im
/// Spezifikations-Review): „Kategorien, Unterkategorien und Zahlungsquellen sind nur löschbar, solange
/// kein einziger Verweis existiert; sonst ausschließlich archivierbar." Für `Haendler` gilt dieselbe
/// Regel entsprechend F-08/Kapitel 5 (archiviert statt gelöscht, solange Historie existiert).
///
/// Welche Verweise zählen, hängt vom Typ ab: Für `Haendler` und `Zahlungsquelle` sind es Ausgaben, für
/// `Unterkategorie` ebenfalls Ausgaben, für `Kategorie` zusätzlich Unterkategorien und seit P9.1 (E-1)
/// Händler mit dieser `standardKategorieID`. Die Nutzermeldung nennt deshalb bewusst keine einzelne
/// Verweisquelle mehr – sie wäre je nach Typ und Auslöser falsch.
public enum StammdatenLoeschFehler: Error, Equatable, Sendable {
    /// Es existiert noch mindestens ein Verweis auf diesen Datensatz: eine (auch
    /// gelöschte/archivierte) Ausgabe oder – bei `Kategorie` – eine Unterkategorie bzw. seit P9.1 (E-1)
    /// ein Händler, der die Kategorie als `standardKategorieID` führt.
    case nochReferenziert
}

extension StammdatenLoeschFehler: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .nochReferenziert:
            return
                "Dieser Eintrag wird noch an anderer Stelle verwendet und kann daher nicht gelöscht werden. Archivieren Sie ihn stattdessen."
        }
    }
}
