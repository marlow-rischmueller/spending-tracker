import Foundation

/// Fehler der Standardquellen-Verträge von `ZahlungsquelleRepository` (P9.1, E-10).
///
/// Beide Fälle sind echte Bedienfehler bzw. Vertragsbrüche des Aufrufers und werden **vor** jeder
/// Kontextmutation geprüft: Ein abgelehnter Standardwechsel hinterlässt weder eine geänderte
/// Markierung noch einen fortgeschriebenen `Installationszustand.lokalerZaehler`.
public enum ZahlungsquelleStandardFehler: Error, Equatable, Sendable {
    /// Zu der übergebenen ID existiert keine Zahlungsquelle.
    case zahlungsquelleUnbekannt
    /// Die übergebene Zahlungsquelle ist archiviert. Eine archivierte Quelle darf nie die
    /// Standardmarkierung tragen (I-6) – auch nicht als Ziel eines ausdrücklichen Wechsels.
    case zahlungsquelleArchiviert
}

extension ZahlungsquelleStandardFehler: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .zahlungsquelleUnbekannt:
            return "Diese Zahlungsquelle existiert nicht mehr und kann nicht als Standard festgelegt werden."
        case .zahlungsquelleArchiviert:
            return
                "Eine archivierte Zahlungsquelle kann nicht als Standard festgelegt werden. Entarchivieren Sie sie zuerst."
        }
    }
}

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
    ///
    /// **`istStandard` wird von dieser Methode nie aus der übergebenen Fassung übernommen
    /// (E-10 Regel 2/3, I-5).** Eine Neuanlage entsteht immer unmarkiert; bei einer Aktualisierung
    /// bleibt die **gespeicherte** Markierung erhalten, unabhängig davon, was die übergebene Fassung
    /// trägt. Der **einzige** Fall, in dem sich der Wert hier überhaupt ändert, ist das Archivieren
    /// (siehe übernächster Absatz) – eine Markierung entsteht über diesen Pfad nie. Damit kann weder das Speichern
    /// einer veralteten Fassung (die die inzwischen gesetzte Markierung nicht kennt) noch das
    /// Entarchivieren einer Quelle die Einzigkeit der Markierung unterlaufen – ein Wechsel läuft
    /// ausschließlich über `standardZahlungsquelleSetzen(id:heute:)` bzw.
    /// `archivierenMitStandardwechsel(id:neuerStandard:heute:)`, die beide atomar arbeiten.
    ///
    /// Wird eine **archivierte** Fassung gespeichert, entfällt eine bestehende Markierung, weil eine
    /// archivierte Standardquelle nach I-6 nicht existieren darf. Der reguläre Bedienweg für diesen
    /// Fall ist `archivierenMitStandardwechsel(...)`, das die Nachfolge zugleich sichtbar entscheidet;
    /// dieser Zweig ist die strukturelle Absicherung dagegen, dass ein anderer Pfad den Zustand
    /// „archivierte Standardquelle" erzeugt.
    ///
    /// - Returns: Die gespeicherte Fassung – `istStandard` trägt darin den tatsächlich persistierten
    ///   Wert, nicht den übergebenen.
    @discardableResult
    func speichern(_ zahlungsquelle: Zahlungsquelle, heute: Kalendertag) async throws -> Zahlungsquelle

    /// Liefert alle Zahlungsquellen, sortiert nach `sortierung` aufsteigend.
    func alle(einschliesslichArchivierter: Bool) async throws -> [Zahlungsquelle]

    /// Löscht die Zahlungsquelle mit der gegebenen ID endgültig.
    ///
    /// - Throws: `StammdatenLoeschFehler.nochReferenziert`, solange noch mindestens eine Ausgabe auf
    ///   diese Zahlungsquelle verweist.
    func loeschen(zahlungsquelleID: UUID) async throws

    /// Setzt die persistierte Standardmarkierung in **einer** Transaktion (E-10, I-5): Die Zielzeile
    /// erhält `istStandard = true`, jede andere Zeile verliert die Markierung. Ein Wechsel ist damit
    /// nie ein Zwei-Schritt-Vorgang, der zwei Standardquellen hinterlassen könnte.
    ///
    /// `id: nil` entfernt **alle** Markierungen. Das ist nicht dasselbe wie „es gibt keine
    /// Standardquelle": Bei genau einer aktiven Quelle greift weiterhin die Ableitungsregel 2 aus
    /// `StandardZahlungsquelle.ermitteln(_:)`.
    ///
    /// Zeilen, deren Markierung sich nicht ändert, bleiben vollständig unberührt – sie erhalten
    /// insbesondere keine neue Änderungskennung. Jede tatsächlich geänderte Zeile erhält nach
    /// ADR-009 §4.3 eine neu vergebene, lokale Änderungskennung; `erstelltAm` bleibt erhalten.
    ///
    /// Bestehende Ausgaben werden nie verändert (I-1a): Die Standardquelle ist ausschließlich eine
    /// Vorbelegung für **neue** Erfassungen.
    ///
    /// - Throws: `ZahlungsquelleStandardFehler.zahlungsquelleUnbekannt` bei unbekannter,
    ///   `.zahlungsquelleArchiviert` bei archivierter Ziel-ID – beides geprüft, bevor irgendetwas
    ///   verändert wird.
    func standardZahlungsquelleSetzen(id: UUID?, heute: Kalendertag) async throws

    /// Archiviert `id` und setzt die Standardmarkierung in **derselben** Transaktion auf
    /// `neuerStandard` (E-10, I-6, T-21).
    ///
    /// Zwei getrennte Aufrufe (erst archivieren, dann umsetzen) könnten zwischen beiden Schritten
    /// scheitern und den nach I-6 verbotenen Zustand „archivierte Standardquelle" hinterlassen –
    /// genau deshalb ist dies eine eigene Operation und keine Abfolge im Aufrufer.
    ///
    /// `neuerStandard: nil` bedeutet „danach trägt keine Quelle die Markierung"; die Oberfläche muss
    /// diese Folge vorher benennen und bestätigen lassen (E-10: nie eine zufällige Auswahl).
    ///
    /// - Throws: `ZahlungsquelleStandardFehler.zahlungsquelleUnbekannt`, wenn `id` oder
    ///   `neuerStandard` unbekannt ist; `.zahlungsquelleArchiviert`, wenn `neuerStandard` bereits
    ///   archiviert ist oder mit `id` übereinstimmt (die zu archivierende Quelle kann nicht ihre
    ///   eigene Nachfolgerin sein). Alle Prüfungen laufen vor jeder Veränderung.
    func archivierenMitStandardwechsel(id: UUID, neuerStandard: UUID?, heute: Kalendertag) async throws
}
