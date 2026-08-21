import Foundation

/// Repository-Schnittstelle für `WiederholungsVorkommnis`. Siehe `WiederholungsSerieRepository` zur
/// Begründung, warum keine `loeschen(...)`-Methode existiert (Entscheidung 9).
public protocol WiederholungsVorkommnisRepository: Sendable {
    func finden(id: UUID) async throws -> WiederholungsVorkommnis?

    /// Prüft **vor** jeder Kontextmutation die K1-Eindeutigkeit `(serieID, faelligkeitsdatum)` bei
    /// Neuanlage, sonst `WiederholungsVorkommnisFehler.terminBereitsVorhanden` – exakt das Muster von
    /// `UnterkategorieSpeichernFehler.nameBereitsVergeben`.
    @discardableResult
    func speichern(_ vorkommnis: WiederholungsVorkommnis, heute: Kalendertag) async throws -> WiederholungsVorkommnis

    func vorkommnisse(serieID: UUID) async throws -> [WiederholungsVorkommnis]
}
