import Foundation

/// Repository-Schnittstelle für `Grabstein` (P6, ADR-009 §4.7).
///
/// Bewusst **kein** öffentliches `speichern` für beliebige Aufrufer: Grabsteine entstehen
/// ausschließlich über `AusgabeRepository.endgueltigLoeschen(...)` (lokale Bereinigung) oder über
/// den Import-Schreiber (empfangene Fassung, ADR-009 §4.4) – nie über einen frei aufrufbaren
/// Schreibpfad, der diese beiden Entstehungswege umgehen könnte.
public protocol GrabsteinRepository: Sendable {
    /// Liefert alle vorhandenen Grabsteine.
    func alle() async throws -> [Grabstein]

    /// Liefert den Grabstein mit der gegebenen ID, oder `nil`.
    func finden(id: UUID) async throws -> Grabstein?
}
