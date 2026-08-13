import Foundation

/// Verbindendes Protokoll für alle Entitäten, die `EntitaetsMetadaten` tragen (Kapitel 5:
/// `Ausgabe`, `Kategorie`, `Unterkategorie`, `Haendler`, `Zahlungsquelle`).
///
/// `mitMetadaten(_:)` ist die einzige Stelle, an der eine Repository-Implementierung die Metadaten
/// einer Entität austauschen kann, ohne jedes Fachfeld einzeln zu kennen. Das wird bei jedem
/// Schreibvorgang gebraucht: Die Vergabe der `Aenderungskennung` ist laut ADR-009 §4.3 „eine
/// Zusicherung der Repository-Schicht, nicht des Aufrufers" – die Repository-Schicht muss also die
/// vom Aufrufer übergebenen Metadaten durch die selbst berechneten ersetzen können, bevor sie
/// persistiert (siehe `Aenderungskennungsvergabe`).
public protocol EntitaetMitMetadaten: Sendable {
    var metadaten: EntitaetsMetadaten { get }

    /// Liefert eine Kopie mit ausgetauschten Metadaten; alle Fachfelder bleiben unverändert.
    func mitMetadaten(_ metadaten: EntitaetsMetadaten) -> Self
}
