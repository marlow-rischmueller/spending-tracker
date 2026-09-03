import Foundation

/// Repository-Schnittstelle für `Kategorie` (F-06, F-07).
///
/// Bewusst kein gemeinsames generisches Basisprotokoll mit den übrigen vier Repository-Protokollen:
/// Ein `associatedtype` aus einem gemeinsamen Basisprotokoll lässt sich pro konformem Typ nur einmal
/// festlegen. Da eine einzelne Implementierung – die künftige SwiftData-Umsetzung in
/// `AusgabenPersistenz` ebenso wie der `SpeicherFake` dieses Pakets – typischerweise alle fünf
/// Repository-Protokolle gleichzeitig auf demselben Typ implementiert (gemeinsamer Zugriff auf einen
/// `ModelContext` bzw. Speicher), würde ein solches Basisprotokoll genau diesen naheliegendsten Fall
/// verhindern. Die gemeinsame Semantik von `speichern(_:heute:)` ist stattdessen hier und in den
/// übrigen vier Protokollen wortgleich dokumentiert.
public protocol KategorieRepository: Sendable {
    /// Liefert die Kategorie mit der gegebenen ID, unabhängig vom Archivierungsstatus, oder `nil`.
    func finden(id: UUID) async throws -> Kategorie?

    /// Legt die Kategorie an oder aktualisiert eine bestehende (Unterscheidung anhand `metadaten.id`).
    ///
    /// Atomar: Bei einem Fehler bleibt der vorherige Zustand vollständig erhalten (ADR-003).
    /// `metadaten.geaendertAm` und `metadaten.aenderungskennung` der übergebenen Kategorie werden
    /// **nicht** übernommen, sondern von der Repository-Schicht nach ADR-009 §4.3 neu berechnet
    /// (`Aenderungskennungsvergabe.metadatenFuerSchreiben`); nur `metadaten.id` und – bei Neuanlage –
    /// `metadaten.erstelltAm` gehen vom Aufrufer aus. `heute` belegt `erstelltAm` (bei Neuanlage) und
    /// `geaendertAm` (immer). Für P3 verbindlich: Das Schreiben der Entität und das Fortschreiben von
    /// `Installationszustand.lokalerZaehler` müssen in derselben Transaktion stattfinden – Details und
    /// Begründung in `docs/architecture/repository-vertraege.md`.
    @discardableResult
    func speichern(_ kategorie: Kategorie, heute: Kalendertag) async throws -> Kategorie

    /// Liefert alle Kategorien, sortiert nach `sortierung` aufsteigend.
    ///
    /// - Parameter einschliesslichArchivierter: `false` blendet archivierte Kategorien aus (Vorgabe
    ///   für Neuanlage-Auswahllisten, F-06); `true` liefert auch sie (Verwaltungsansicht, Historie).
    func alle(einschliesslichArchivierter: Bool) async throws -> [Kategorie]

    /// Löscht die Kategorie mit der gegebenen ID endgültig.
    ///
    /// - Throws: `StammdatenLoeschFehler.nochReferenziert`, solange noch mindestens eine Ausgabe,
    ///   Unterkategorie oder – seit P9.1 (E-1) – ein Händler über seine `standardKategorieID` auf diese
    ///   Kategorie verweist; auch wenn eine solche Ausgabe im Papierkorb liegt.
    ///   Die Kategorie „Sonstiges" ist über `Kategorie.archivieren()` bereits vor dem Archivieren
    ///   geschützt (F-07); ein zusätzlicher Schutz vor dem Löschen ist hier nicht nötig, da sie
    ///   praktisch immer referenziert sein wird.
    ///
    /// Das Argument heißt bewusst `kategorieID`, nicht `id`: Eine einzelne Implementierung (die
    /// künftige `AusgabenPersistenz`-Umsetzung ebenso wie ein Test-Doppelgänger) erfüllt typischerweise
    /// alle vier Stammdaten-Repository-Protokolle gleichzeitig; ein gleichlautendes `loeschen(id:)` in
    /// allen vieren wäre auf einem einzelnen Typ nicht mehr eindeutig überladbar.
    func loeschen(kategorieID: UUID) async throws
}
