import Foundation

/// Repository-Schnittstelle für `Haendler` (F-05).
///
/// Siehe `KategorieRepository` zur Begründung, warum dies kein generisches Basisprotokoll mit den
/// übrigen Repository-Protokollen teilt.
public protocol HaendlerRepository: Sendable {
    /// Liefert den Händler mit der gegebenen ID, unabhängig vom Archivierungsstatus, oder `nil`.
    func finden(id: UUID) async throws -> Haendler?

    /// Legt den Händler an oder aktualisiert einen bestehenden (Unterscheidung anhand
    /// `metadaten.id`). Semantik von Atomarität und Metadatenvergabe wie bei
    /// `KategorieRepository.speichern(_:heute:)`.
    @discardableResult
    func speichern(_ haendler: Haendler, heute: Kalendertag) async throws -> Haendler

    /// Liefert alle Händler, sortiert nach Anzeigename.
    func alle(einschliesslichArchivierter: Bool) async throws -> [Haendler]

    /// Liefert Vorschläge für die gegebene, noch unvollständige Eingabe (F-05): nicht archivierte
    /// Händler, deren `normalisierterSuchwert()` die ebenso normalisierte Eingabe enthält
    /// (`Haendler.normalisiert(_:)`).
    ///
    /// Reine Fundstelle für Vorschläge – niemals eine automatische Gleichsetzung (K12). Die
    /// Entscheidung, einen Vorschlag zu übernehmen oder einen zweiten Händler mit abweichender
    /// Schreibweise anzulegen, bleibt bei der Person.
    func vorschlaege(fuerEingabe text: String) async throws -> [Haendler]

    /// Löscht den Händler mit der gegebenen ID endgültig.
    ///
    /// - Throws: `StammdatenLoeschFehler.nochReferenziert`, solange noch mindestens eine Ausgabe auf
    ///   diesen Händler verweist.
    func loeschen(haendlerID: UUID) async throws
}
