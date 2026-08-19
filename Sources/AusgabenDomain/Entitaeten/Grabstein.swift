import Foundation

/// Der endgültige Rest einer entgültig gelöschten `Ausgabe` (ADR-009 §4.7, F-10, K5).
///
/// Entsteht ausschließlich über `AusgabeRepository.endgueltigLoeschen(ausgabeID:heute:)` (lokale
/// Bereinigung nach 30 Tagen) oder über den Import-Schreiber (empfangene Fassung, ADR-009 §4.4) –
/// nie über ein frei aufrufbares `speichern(_:)`. Nimmt am Vergleich aus ADR-009 §4.5 teil wie jede
/// andere Fassung (siehe `AusgabeFassung`, `Vorrang`).
public struct Grabstein: Equatable, Hashable, Sendable {
    /// Die ID der endgültig gelöschten Entität (bei P6 immer einer `Ausgabe`).
    public let id: UUID
    /// Immer `.ausgabe` in P6 – siehe `EntitaetsTyp`-Dokumentation.
    public let entitaetsTyp: EntitaetsTyp
    public let aenderungskennung: Aenderungskennung

    public init(id: UUID, entitaetsTyp: EntitaetsTyp, aenderungskennung: Aenderungskennung) {
        self.id = id
        self.entitaetsTyp = entitaetsTyp
        self.aenderungskennung = aenderungskennung
    }
}

extension Grabstein: Codable {
    private enum CodingKeys: String, CodingKey {
        case id, entitaetsTyp, aenderungskennung
    }
}
