import Foundation

/// Ergebnis eines vollständigen Erzeugungslaufs, je Serie nur enthalten, wenn mindestens eine neue
/// Ausgabe entstanden ist (spärliches Dictionary).
public struct WiederholungsErzeugungsErgebnis: Equatable, Sendable {
    public let neueAusgabenJeSerie: [UUID: [Ausgabe]]

    public init(neueAusgabenJeSerie: [UUID: [Ausgabe]]) {
        self.neueAusgabenJeSerie = neueAusgabenJeSerie
    }
}

/// Führt einen vollständigen Erzeugungslauf über **alle** Serien aus (ADR-005 §4.5, Entscheidungen
/// 7/11 der P7-Akzeptanzmatrix).
public protocol WiederholungsErzeugung: Sendable {
    /// Liest Serien, Versionen, Pausen und vorhandene Vorkommnisse aller Serien, berechnet je Serie
    /// fehlende Termine bis `heute` (`WiederholungsFaelligkeitsberechnung`) und schreibt alle daraus
    /// entstehenden `Ausgabe`-/`WiederholungsVorkommnis`-Paare aller Serien gemeinsam in **einem**
    /// Speichervorgang. Lesen, Berechnen und Schreiben liegen ohne Unterbrechungspunkt in derselben
    /// aktor-isolierten Operation. Ein Fehler an beliebiger Stelle hinterlässt keinen Teilbestand für
    /// irgendeine Serie (Invariante 13). Serien ohne fällige Termine tragen nichts zum Ergebnis bei –
    /// kein Fehlerfall.
    ///
    /// Wird ausschließlich über `WiederholungsErzeugungsLauf` aufgerufen, nie direkt (Entscheidung 8)
    /// – die Laufsperre liegt dort, nicht in dieser Implementierung.
    func vollstaendigenLaufDurchfuehren(heute: Kalendertag) async throws -> WiederholungsErzeugungsErgebnis
}
