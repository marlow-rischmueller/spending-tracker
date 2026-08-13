import Foundation

/// Zugriff auf den Installationszustand (ADR-009 §4.2).
///
/// Getrennt von den Entitäts-Repositories, weil `Installationszustand` kein Nutzerinhalt ist: Er wird
/// nie exportiert, nie über `speichern(_:heute:)` einer Entität geschrieben und von keinem Import
/// überschrieben (ADR-007 §4.7) – lediglich sein `lokalerZaehler` wird beim Empfang fremder Fassungen
/// angehoben. Eine eigene, schlanke Schnittstelle macht diese Sonderrolle strukturell sichtbar, statt
/// sie als Sonderfall in einem der Entitäts-Repositories zu verstecken.
public protocol InstallationszustandSpeicher: Sendable {
    /// Liefert den aktuellen Installationszustand. Bei der allerersten Ausführung einer Installation
    /// erzeugt die Implementierung eine neue `geraeteID` und einen Zähler von 0.
    func lesen() async throws -> Installationszustand

    /// Persistiert den gegebenen Installationszustand vollständig.
    func schreiben(_ zustand: Installationszustand) async throws
}
