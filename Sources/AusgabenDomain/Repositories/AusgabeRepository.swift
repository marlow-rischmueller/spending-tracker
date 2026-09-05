import Foundation

/// Repository-Schnittstelle für `Ausgabe` (F-02, F-09, F-10, F-20, Kapitel 5).
///
/// Siehe `KategorieRepository` zur Begründung, warum dies kein generisches Basisprotokoll mit den
/// übrigen Repository-Protokollen teilt.
///
/// Es gibt bewusst keine eigenen Methoden für „in den Papierkorb verschieben" oder
/// „wiederherstellen": Beides sind reguläre inhaltliche Änderungen (`Ausgabe.geloescht(am:)` /
/// `Ausgabe.wiederhergestellt()`), die wie jede andere Bearbeitung über `speichern(_:heute:)` laufen
/// und dabei ganz normal eine neue Änderungskennung erhalten (ADR-009 §4.3). Die endgültige
/// 30-Tage-Bereinigung mit Grabstein (K5, ADR-009 §4.7, P6) ist dagegen `endgueltigLoeschen(...)`
/// unten.
public protocol AusgabeRepository: Sendable {
    /// Liefert die Ausgabe mit der gegebenen ID, unabhängig von Herkunft oder Papierkorb-Status, oder
    /// `nil`.
    func finden(id: UUID) async throws -> Ausgabe?

    /// Legt die Ausgabe an oder aktualisiert eine bestehende (Unterscheidung anhand `metadaten.id`).
    /// Semantik von Atomarität und Metadatenvergabe wie bei
    /// `KategorieRepository.speichern(_:heute:)`.
    @discardableResult
    func speichern(_ ausgabe: Ausgabe, heute: Kalendertag) async throws -> Ausgabe

    /// Löscht die Ausgabe-Zeile mit der gegebenen ID endgültig und legt im selben Speichervorgang
    /// einen `Grabstein` mit neu vergebener Änderungskennung an (P6, F-10, ADR-009 §4.3 „endgültiges
    /// Löschen" ist eine lokale fachliche Änderung).
    ///
    /// - Throws: `PapierkorbFehler.nichtImPapierkorb`, wenn die Ausgabe nicht zuvor per
    ///   `geloescht(am:)` in den Papierkorb verschoben wurde, `PapierkorbFehler.nichtGefunden`, wenn
    ///   die ID unbekannt ist.
    /// - Returns: Der neu angelegte Grabstein.
    @discardableResult
    func endgueltigLoeschen(ausgabeID: UUID, heute: Kalendertag) async throws -> Grabstein

    /// Liefert die Ausgaben, die auf `filter` passen, in der gegebenen `sortierung`. Bei Gleichstand
    /// im Sortierschlüssel gilt die in `AusgabenSortierung` dokumentierte stabile Sekundärordnung.
    ///
    /// - Parameter limit: Begrenzt die Anzahl der zurückgelieferten Ausgaben (z. B. F-17 „jüngste
    ///   Ausgaben"). `nil` bedeutet: keine Begrenzung. `0` ist gültig und liefert ein leeres Ergebnis –
    ///   kein Fehler, weil „liefere die letzten 0 Ausgaben" eine sinnvolle, wenn auch triviale Anfrage
    ///   ist (z. B. ein deaktiviertes, aber nicht entferntes Übersichts-Widget). Bewusst keine
    ///   weitergehende Seitenblätterung (Offset/Cursor) – die Übersicht/Auswertungen (F-17ff.)
    ///   brauchen nur eine begrenzte Kopfmenge, keine Seiten, und die durchsuchbare Liste (F-20) ist
    ///   mit `zeitraum`/`volltext` bereits eingegrenzt, bevor Seitenblätterung überhaupt zum Thema
    ///   würde.
    /// - Throws: `AusgabenSuchfehler.ungueltigesLimit`, wenn `limit` negativ ist (siehe
    ///   `AusgabenSuche.validiertesLimit(_:)`, das jede Implementierung dafür verwenden soll statt die
    ///   Prüfung zu duplizieren).
    func suchen(
        _ filter: AusgabenFilter,
        sortierung: AusgabenSortierung,
        limit: Int?
    ) async throws -> [Ausgabe]

    /// Liefert die Ausgaben, die auf `filter` passen – **dieselbe vollständige Filtersemantik** wie
    /// `suchen(...)` (alle acht Felder von `AusgabenFilter`, einschließlich `nurPapierkorb`), aber
    /// **ohne zugesicherte Ergebnisreihenfolge**. Es gibt bewusst weder einen Sortierungs- noch einen
    /// Limitparameter – die Kombination „unsortiert + `limit`" wäre fachlich bedeutungslos (eine auf
    /// wenige Zeilen begrenzte, aber nicht sortierte Anfrage liefert beliebige, nicht die
    /// tatsächlich jüngsten/größten Treffer) und ist mit dieser Signatur strukturell nicht
    /// formulierbar, statt nur zur Laufzeit abgelehnt zu werden.
    ///
    /// **Ausschließlich für Aufrufer, deren Ergebnis fachlich reihenfolgeunabhängig ist** – etwa eine
    /// Summe, eine Zählung oder eine Dictionary-Akkumulation. Der Rückgabetyp `[Ausgabe]` bleibt
    /// indizierbar; `.first`, `.prefix` oder jede andere positionsabhängige Auswertung des Ergebnisses
    /// interpretiert eine **zufällige** Reihenfolge fachlich und ist damit ein Fehler, den diese
    /// Methode nicht verhindert – siehe `docs/architecture/repository-vertraege.md`.
    func ausgabenOhneReihenfolge(_ filter: AusgabenFilter) async throws -> [Ausgabe]

    /// Liefert `true`, sobald irgendeine nicht im Papierkorb befindliche Ausgabe existiert –
    /// unabhängig von jedem `AusgabenFilter` (F-20, Opus-Review-Befund N-1/I-1, P9-Nachbesserung
    /// Runde 2). Eine reine, vom Filter losgelöste Existenzfrage für den gefilterten-vs-echten
    /// Leerzustandstext einer Liste: „gibt es überhaupt eine aktive Ausgabe, unabhängig davon, ob sie
    /// in den aktuellen Filter fällt".
    ///
    /// Bewusst **kein** `suchen(AusgabenFilter(), limit: 1)`: `suchen(...)` liefert `[Ausgabe]`
    /// (Mapping, stabile Sortierung), aber der `limit`-Vertrag begrenzt erst *nach* vollständigem
    /// Fetch und vollständiger Sortierung (Entscheidung 16 sortiert bewusst vorab extrahierte
    /// Schlüssel aller Treffer, nicht nur der ersten `limit`) – für eine reine Existenzfrage ohne
    /// jede Sortier-/Mapping-Anforderung wäre das eine vollständige Tabellenmaterialisierung nur für
    /// eine Ja/Nein-Antwort. `gibtEsAktiveAusgabe()` ist deshalb ein eigener, engerer Vertrag: höchstens
    /// eine Zeile wird materialisiert, es wird nicht sortiert und nicht auf `Ausgabe` gemappt.
    func gibtEsAktiveAusgabe() async throws -> Bool
}

extension AusgabeRepository {
    /// Bequemlichkeitsüberladung ohne Begrenzung.
    public func suchen(_ filter: AusgabenFilter, sortierung: AusgabenSortierung = .datumAbsteigend) async throws
        -> [Ausgabe]
    {
        try await suchen(filter, sortierung: sortierung, limit: nil)
    }
}
