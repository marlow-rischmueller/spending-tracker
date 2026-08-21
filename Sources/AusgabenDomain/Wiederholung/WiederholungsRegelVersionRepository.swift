import Foundation

/// Repository-Schnittstelle für `WiederholungsRegelVersion`. Siehe `WiederholungsSerieRepository` zur
/// Begründung, warum keine `loeschen(...)`-Methode existiert (Entscheidung 9).
public protocol WiederholungsRegelVersionRepository: Sendable {
    func finden(id: UUID) async throws -> WiederholungsRegelVersion?

    @discardableResult
    func speichern(_ version: WiederholungsRegelVersion, heute: Kalendertag) async throws -> WiederholungsRegelVersion

    /// Alle Versionen der Serie, aufsteigend nach `wirksamAb`. Kein Gleichstand-Tie-Break nötig, weil
    /// `wirksamAb` je Serie eindeutig sein muss (im Gegensatz zu `AusgabenSortierung`).
    func versionen(serieID: UUID) async throws -> [WiederholungsRegelVersion]
}
