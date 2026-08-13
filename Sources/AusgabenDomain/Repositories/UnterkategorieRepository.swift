import Foundation

/// Fehler beim Speichern einer `Unterkategorie`.
public enum UnterkategorieSpeichernFehler: Error, Equatable, Sendable {
    /// Innerhalb derselben Elternkategorie existiert bereits eine Unterkategorie mit diesem Namen
    /// (Kapitel 5: „Eindeutig nur innerhalb der Elternkategorie"). Der Vergleich ist Aufgabe der
    /// Repository-Schicht, weil er einen Bestand über mehrere Datensätze hinweg voraussetzt.
    case nameBereitsVergeben
}

extension UnterkategorieSpeichernFehler: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .nameBereitsVergeben:
            return "In dieser Kategorie gibt es bereits eine Unterkategorie mit diesem Namen."
        }
    }
}

/// Repository-Schnittstelle für `Unterkategorie` (F-06).
///
/// Siehe `KategorieRepository` zur Begründung, warum dies kein generisches Basisprotokoll mit den
/// übrigen Repository-Protokollen teilt.
public protocol UnterkategorieRepository: Sendable {
    /// Liefert die Unterkategorie mit der gegebenen ID, unabhängig vom Archivierungsstatus, oder `nil`.
    func finden(id: UUID) async throws -> Unterkategorie?

    /// Legt die Unterkategorie an oder aktualisiert eine bestehende (Unterscheidung anhand
    /// `metadaten.id`). Semantik von Atomarität und Metadatenvergabe wie bei
    /// `KategorieRepository.speichern(_:heute:)`.
    ///
    /// - Throws: `UnterkategorieSpeichernFehler.nameBereitsVergeben`, wenn innerhalb derselben
    ///   Elternkategorie bereits eine andere Unterkategorie mit diesem Namen existiert.
    @discardableResult
    func speichern(_ unterkategorie: Unterkategorie, heute: Kalendertag) async throws -> Unterkategorie

    /// Liefert alle Unterkategorien der gegebenen Elternkategorie, sortiert nach `sortierung`
    /// aufsteigend.
    func fuerKategorie(_ kategorieID: UUID, einschliesslichArchivierter: Bool) async throws -> [Unterkategorie]

    /// Löscht die Unterkategorie mit der gegebenen ID endgültig.
    ///
    /// - Throws: `StammdatenLoeschFehler.nochReferenziert`, solange noch mindestens eine Ausgabe auf
    ///   diese Unterkategorie verweist.
    func loeschen(unterkategorieID: UUID) async throws
}
