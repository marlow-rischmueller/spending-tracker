import Foundation

/// Der für die Oberfläche sichtbare Zustand einer `WiederholungsSerie` (Kapitel 4 der
/// Produktspezifikation: „Die Regelübersicht zeigt aktive, pausierte und archivierte Regeln
/// getrennt"). Reine, persistenzfreie Klassifikation – P8-Akzeptanzmatrix Entscheidung 4: Die Frage,
/// wann eine Serie „pausiert" gilt, ist Fachlogik (dieselbe Abdeckungsregel wie
/// `WiederholungsFaelligkeitsberechnung`), keine reine Anzeigefrage.
public enum WiederholungsSerieStatus: Equatable, Hashable, Sendable {
    case aktiv
    case pausiert
    case gekuendigt

    /// `gekuendigt` hat Vorrang, sobald `serie.beendetAm != nil` – unabhängig von einer zusätzlich
    /// laufenden Pause (P8-Akzeptanzmatrix Invariante 1). Sonst `pausiert`, wenn `heute` von
    /// mindestens einer Pause der Serie abgedeckt wird (`pause.von <= heute &&
    /// (pause.bis == nil || pause.bis >= heute)` – exakt dieselbe Abdeckungsregel wie
    /// `WiederholungsFaelligkeitsberechnung`, P8-Akzeptanzmatrix Invariante 2). Sonst `aktiv`.
    public static func ermitteln(
        serie: WiederholungsSerie,
        pausen: [Wiederholungspause],
        heute: Kalendertag
    ) -> WiederholungsSerieStatus {
        if serie.beendetAm != nil {
            return .gekuendigt
        }
        let istPausiert = pausen.contains { pause in
            pause.von <= heute && (pause.bis.map { $0 >= heute } ?? true)
        }
        return istPausiert ? .pausiert : .aktiv
    }
}
