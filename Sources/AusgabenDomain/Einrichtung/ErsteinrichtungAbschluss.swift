import Foundation

/// Schreibt das Ergebnis der Ersteinrichtung (F-01) – die Standardkategorien und die im
/// Einrichtungsablauf gewählten Zahlungsquellen – in einer einzigen, aktor-isolierten Operation.
///
/// Eng auf den P4-Anwendungsfall zugeschnitten: eine einmalige, kleine Menge neuer Entitäten aus genau
/// zwei Stammdatentypen. Bewusst **keine** generische Mehr-Entitäten-/Mehr-Repository-
/// Transaktionsschnittstelle für spätere, größere Anwendungsfälle (Import/Restore in P6, wiederkehrende
/// Erzeugung in P7) – die haben andere Anforderungen (variable Entitätsmengen und -typen, ggf. sehr
/// große Mengen) und verdienen eine eigene, dann tatsächlich benötigte Entscheidung statt einer hier
/// vorweggenommenen Abstraktion.
public protocol ErsteinrichtungAbschluss: Sendable {
    /// Legt `kategorien` und `zahlungsquellen` gemeinsam an, sofern noch keine einzige Kategorie
    /// existiert – Prüfung und Schreiben finden in **derselben** aktor-isolierten Operation statt, nicht
    /// in zwei getrennten Aufrufen. Beide Listen enthalten ausschließlich neue Entitäten (frische
    /// `EntitaetsMetadaten.neuAngelegt(heute:)`); eine Aktualisierung bestehender Einträge ist über
    /// diesen Weg nicht vorgesehen – dafür bleiben die bestehenden Einzel-Repositories zuständig.
    ///
    /// Zwei Fehlerarten, die eine getrennte „Ist der Bestand leer?"-Prüfung durch den Aufrufer vor
    /// diesem Aufruf nicht ausschließen könnte, werden dadurch strukturell vermieden:
    ///
    /// - Ein Fehler zwischen zwei Einzel-Speichervorgängen könnte dauerhaft unvollständige
    ///   Standardkategorien hinterlassen, während ein nichtleerer Kategorienbestand bereits als
    ///   abgeschlossene Einrichtung gälte – die Ersteinrichtung würde nie erneut angeboten und der
    ///   Fehlzustand nie behoben. Ausgeschlossen durch die Atomarität dieser einen Operation.
    /// - Zwei sich zeitlich überlappende Aufrufe (Prüfung → Schreiben in zwei Schritten, jeweils für
    ///   sich aktor-isoliert, aber nicht die Kombination) könnten beide einen leeren Bestand sehen und
    ///   beide schreiben – doppelte Standardkategorien. Ausgeschlossen, weil Prüfung und Schreiben hier
    ///   eine einzige aktor-isolierte Operation sind, die nicht zwischen Prüfung und Schreiben
    ///   unterbrochen werden kann.
    ///
    /// - Returns: `true`, wenn in diesem Aufruf tatsächlich geschrieben wurde; `false` bei bereits
    ///   vorhandenem Kategorienbestand (No-op, Idempotenz).
    @discardableResult
    func abschliessen(kategorien: [Kategorie], zahlungsquellen: [Zahlungsquelle], heute: Kalendertag) async throws
        -> Bool
}
