import Foundation

/// Fehler bei `AusgabeRepository.endgueltigLoeschen(ausgabeID:heute:)`.
public enum PapierkorbFehler: Error, Equatable, Sendable {
    /// Die Ausgabe existiert, liegt aber nicht im Papierkorb (`geloeschtAm == nil`). Endgültiges
    /// Löschen setzt laut Vertrag voraus, dass die Ausgabe zuvor per `geloescht(am:)` in den
    /// Papierkorb verschoben wurde.
    case nichtImPapierkorb
    /// Die ID ist unbekannt.
    case nichtGefunden
}

extension PapierkorbFehler: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .nichtImPapierkorb:
            return "Diese Ausgabe liegt nicht im Papierkorb und kann daher nicht endgültig gelöscht werden."
        case .nichtGefunden:
            return "Diese Ausgabe wurde nicht gefunden."
        }
    }
}
