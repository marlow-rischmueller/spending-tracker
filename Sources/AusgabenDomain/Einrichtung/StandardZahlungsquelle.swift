import Foundation

/// Reine, deterministische Regeln rund um die Standard-Zahlungsquelle (P9.1, E-10) – ohne
/// Persistenzbezug, damit dieselbe Logik die Vorbelegung in der Erfassung, die Kennzeichnung in der
/// Verwaltung, die Import-Wirkungsübersicht **und** den tatsächlichen Schreibvorgang trägt.
///
/// **Zwei ausdrücklich getrennte Begriffe:**
///
/// - Die **persistierte Markierung** ist `Zahlungsquelle.istStandard`. Sie wird ausschließlich über
///   `ZahlungsquelleRepository.standardZahlungsquelleSetzen(id:heute:)` bzw.
///   `archivierenMitStandardwechsel(...)` gesetzt und durch `normalisieren(_:)` nach jedem Import
///   wieder eindeutig gemacht.
/// - Die **wirksame Standardquelle** ist das Ergebnis von `ermitteln(_:)`. Sie kann auch ohne jede
///   Markierung existieren (genau eine aktive Quelle) und ist nie eine archivierte Quelle (I-6).
///
/// Die Unterscheidung ist bewusst: `id: nil` in `standardZahlungsquelleSetzen(...)` entfernt die
/// Markierungen, hebt aber die Ableitungsregel 2 nicht auf – bei genau einer aktiven Quelle bleibt
/// diese die wirksame Standardquelle. Wer nur `istStandard` liest, sieht deshalb nicht dasselbe wie
/// die Erfassung.
public enum StandardZahlungsquelle {

    /// Die wirksame Standard-Zahlungsquelle nach E-10, oder `nil`, wenn es keine gibt.
    ///
    /// Reihenfolge der Regeln:
    /// 1. Genau eine **aktive** Quelle mit `istStandard == true` → diese.
    /// 2. Keine markierte, aber **genau eine** aktive Quelle insgesamt → diese (eindeutig, nicht
    ///    geraten).
    /// 3. Keine aktive Quelle oder mehrere aktive ohne Markierung → `nil`. Eine Schnellerfassung
    ///    speichert dann ohne Zahlungsquelle (nach F-02 zulässig).
    /// 4. Mehrere markierte aktive Quellen (nur durch einen fremden Merge-Import erreichbar):
    ///    kleinste `sortierung`, bei Gleichstand kleinster `metadaten.id.uuidString` – ein fester,
    ///    reproduzierbarer Wert statt Zufallsreihenfolge, analog zu `Schnellkategorien`.
    ///
    /// Archivierte Quellen sind nie wirksame Standardquelle und zählen auch für Regel 2 nicht mit
    /// (I-6). Die Eingabereihenfolge beeinflusst das Ergebnis nicht.
    public static func ermitteln(_ zahlungsquellen: [Zahlungsquelle]) -> Zahlungsquelle? {
        let aktive = zahlungsquellen.filter { !$0.archiviert }
        let markierte = aktive.filter(\.istStandard)
        guard markierte.isEmpty else {
            return markierte.min(by: vorrangReihenfolge)
        }
        return aktive.count == 1 ? aktive.first : nil
    }

    /// Das Ergebnis von `normalisieren(_:)`: welche persistierte Markierung bestehen bleibt und
    /// welche gelöscht werden müssen, damit I-5 und I-6 wieder gelten.
    public struct Normalisierung: Equatable, Sendable {
        /// Die Quelle, deren Markierung bestehen bleibt – `nil`, wenn danach keine Markierung
        /// existiert. Bewusst „höchstens eine" statt „genau eine": Nach einem Import ohne jede
        /// Markierung, nach dem Archivieren der bisherigen Standardquelle und in einem Bestand ganz
        /// ohne Zahlungsquellen gibt es legitim keine, und eine erzwungene Auswahl wäre genau die
        /// von E-10 ausgeschlossene „zufällige Auswahl".
        public let markierungBleibt: UUID?
        /// Die Quellen, deren persistierte Markierung gelöscht werden muss – aufsteigend nach
        /// `sortierung`, bei Gleichstand nach `metadaten.id.uuidString`, damit Vorschau und
        /// Schreibvorgang dieselbe, reproduzierbare Reihenfolge zeigen.
        public let markierungenLoeschen: [Zahlungsquelle]

        public init(markierungBleibt: UUID?, markierungenLoeschen: [Zahlungsquelle]) {
            self.markierungBleibt = markierungBleibt
            self.markierungenLoeschen = markierungenLoeschen
        }

        /// `true`, wenn keine einzige Markierung verworfen wird – der Regelfall.
        public var istUnveraendert: Bool { markierungenLoeschen.isEmpty }
    }

    /// Macht die persistierten Markierungen eines Bestands wieder eindeutig (I-5, I-6).
    ///
    /// Tragen mehrere **aktive** Quellen die Markierung, bleibt genau die nach Regel 4 von
    /// `ermitteln(_:)` gewählte bestehen; alle übrigen verlieren sie. Die Markierung einer
    /// **archivierten** Quelle wird immer gelöscht – eine archivierte Standardquelle darf nach I-6
    /// gar nicht erst entstehen.
    ///
    /// Setzt bewusst **keine** Markierung, wo keine existiert: Die Ableitungsregel 2 aus
    /// `ermitteln(_:)` liefert in diesem Fall bereits eine wirksame Standardquelle, ohne den Bestand
    /// zu verändern. Ein Schreibvorgang wäre hier eine stille Datenänderung ohne Nutzen.
    ///
    /// Reine Funktion über einem beliebigen Bestand – der Aufrufer entscheidet, ob er sie auf einen
    /// vorhergesagten Endbestand (Wirkungsübersicht) oder auf die tatsächlich geschriebenen Zeilen
    /// (Import-Schreibvorgang) anwendet. Genau diese Wiederverwendung sichert zu, dass Vorschau und
    /// Schreibvorgang dieselbe Aussage treffen.
    public static func normalisieren(_ zahlungsquellen: [Zahlungsquelle]) -> Normalisierung {
        let markierte = zahlungsquellen.filter(\.istStandard)
        let gewinner = markierte.filter { !$0.archiviert }.min(by: vorrangReihenfolge)
        let zuLoeschen =
            markierte
            .filter { $0.metadaten.id != gewinner?.metadaten.id }
            .sorted(by: vorrangReihenfolge)
        return Normalisierung(markierungBleibt: gewinner?.metadaten.id, markierungenLoeschen: zuLoeschen)
    }

    /// Fester Vorrang bei mehreren gleichrangigen Quellen (E-10 Regel 4): kleinste `sortierung`, bei
    /// Gleichstand kleinster `metadaten.id.uuidString`. `sortierung` allein genügt nicht – sie ist
    /// nicht eindeutig, insbesondere nicht nach einem Merge zweier unabhängig gepflegter Bestände.
    private static func vorrangReihenfolge(_ erste: Zahlungsquelle, _ zweite: Zahlungsquelle) -> Bool {
        guard erste.sortierung == zweite.sortierung else { return erste.sortierung < zweite.sortierung }
        return erste.metadaten.id.uuidString < zweite.metadaten.id.uuidString
    }
}
