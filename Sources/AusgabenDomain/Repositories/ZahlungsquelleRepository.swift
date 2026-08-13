import Foundation

/// Repository-Schnittstelle für `Zahlungsquelle` (F-08).
///
/// Siehe `KategorieRepository` zur Begründung, warum dies kein generisches Basisprotokoll mit den
/// übrigen Repository-Protokollen teilt.
public protocol ZahlungsquelleRepository: Sendable {
    /// Liefert die Zahlungsquelle mit der gegebenen ID, unabhängig vom Archivierungsstatus, oder `nil`.
    func finden(id: UUID) async throws -> Zahlungsquelle?

    /// Legt die Zahlungsquelle an oder aktualisiert eine bestehende (Unterscheidung anhand
    /// `metadaten.id`). Semantik von Atomarität und Metadatenvergabe wie bei
    /// `KategorieRepository.speichern(_:heute:)`.
    @discardableResult
    func speichern(_ zahlungsquelle: Zahlungsquelle, heute: Kalendertag) async throws -> Zahlungsquelle

    /// Liefert alle Zahlungsquellen, sortiert nach `sortierung` aufsteigend.
    func alle(einschliesslichArchivierter: Bool) async throws -> [Zahlungsquelle]

    /// Löscht die Zahlungsquelle mit der gegebenen ID endgültig.
    ///
    /// - Throws: `StammdatenLoeschFehler.nochReferenziert`, solange noch mindestens eine Ausgabe auf
    ///   diese Zahlungsquelle verweist.
    func loeschen(zahlungsquelleID: UUID) async throws
}
