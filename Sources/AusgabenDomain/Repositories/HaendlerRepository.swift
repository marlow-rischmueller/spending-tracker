import Foundation

/// Fehler beim Speichern eines `Haendler`.
public enum HaendlerSpeichernFehler: Error, Equatable, Sendable {
    /// Die gesetzte `standardKategorieID` zeigt auf keine vorhandene Kategorie (E-1). Die Prüfung ist
    /// Aufgabe der Repository-Schicht, weil sie einen Bestand über mehrere Datensätze hinweg
    /// voraussetzt – das Schema selbst trägt aus CloudKit-Gründen keine harte Fremdschlüssel-Zusicherung
    /// (ADR-004 §4), analog zu `UnterkategorieSpeichernFehler.nameBereitsVergeben`.
    case standardKategorieUnbekannt
}

extension HaendlerSpeichernFehler: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .standardKategorieUnbekannt:
            return "Die gewählte Standardkategorie existiert nicht mehr."
        }
    }
}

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
    ///
    /// Berührt ausschließlich die Händlerzeile: Eine geänderte `standardKategorieID` ist eine reine
    /// Vorbelegung für **künftige** Erfassungen und schreibt niemals eine bestehende `Ausgabe` um
    /// (I-1, E-1).
    ///
    /// - Throws: `HaendlerSpeichernFehler.standardKategorieUnbekannt`, wenn `standardKategorieID`
    ///   gesetzt ist und auf keine vorhandene Kategorie zeigt.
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
