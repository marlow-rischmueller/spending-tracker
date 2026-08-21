import Foundation

/// Repository-Schnittstelle für `WiederholungsSerie` (F-11 bis F-16).
///
/// Bewusst keine `loeschen(...)`-Methode (Entscheidung 9 der P7-Akzeptanzmatrix): F-11–F-16 kennen
/// kein Entfernen einer Serie, nur Kündigung als fachliche Zustandsänderung über `speichern(_:heute:)`.
public protocol WiederholungsSerieRepository: Sendable {
    func finden(id: UUID) async throws -> WiederholungsSerie?

    /// Legt die Serie an oder aktualisiert eine bestehende (Unterscheidung anhand `metadaten.id`).
    /// Semantik von Atomarität und Metadatenvergabe wie bei `KategorieRepository.speichern(_:heute:)`.
    @discardableResult
    func speichern(_ serie: WiederholungsSerie, heute: Kalendertag) async throws -> WiederholungsSerie

    func alle() async throws -> [WiederholungsSerie]
}
