import Foundation

/// Repository-Schnittstelle für `Wiederholungspause`. Siehe `WiederholungsSerieRepository` zur
/// Begründung, warum keine `loeschen(...)`-Methode existiert (Entscheidung 9).
public protocol WiederholungspauseRepository: Sendable {
    func finden(id: UUID) async throws -> Wiederholungspause?

    @discardableResult
    func speichern(_ pause: Wiederholungspause, heute: Kalendertag) async throws -> Wiederholungspause

    func pausen(serieID: UUID) async throws -> [Wiederholungspause]
}
