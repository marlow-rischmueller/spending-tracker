import Foundation

/// Aktualisiert eine erzeugte Ausgabe und markiert das zugehörige Vorkommnis atomar als Ausnahme
/// (F-14).
public protocol WiederholungsAusnahmeBearbeitung: Sendable {
    /// - Throws: `WiederholungsAusnahmeBearbeitungFehler.ausgabeVorkommnisInkonsistent`, wenn
    ///   `vorkommnis.ausgabeID != ausgabe.metadaten.id` (Vertragsfehler, kein Schreibvorgang);
    ///   `WiederholungsAusnahmeBearbeitungFehler.vorkommnisNichtGefunden`, wenn `vorkommnisID`
    ///   unbekannt ist.
    @discardableResult
    func bearbeiten(
        ausgabe: Ausgabe,
        vorkommnisID: UUID,
        heute: Kalendertag
    ) async throws -> (ausgabe: Ausgabe, vorkommnis: WiederholungsVorkommnis)
}

/// Fehler bei `WiederholungsAusnahmeBearbeitung.bearbeiten(...)`.
public enum WiederholungsAusnahmeBearbeitungFehler: Error, Equatable, Sendable {
    case vorkommnisNichtGefunden
    case ausgabeVorkommnisInkonsistent
}

extension WiederholungsAusnahmeBearbeitungFehler: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .vorkommnisNichtGefunden:
            return "Dieses Vorkommnis wurde nicht gefunden."
        case .ausgabeVorkommnisInkonsistent:
            return "Die Ausgabe gehört nicht zu diesem Vorkommnis."
        }
    }
}
