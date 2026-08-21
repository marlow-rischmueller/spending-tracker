import Foundation

extension Terminanker {
    /// Leitet den Anker aus einem Datum ab (ADR-005 §4.3: „Beim Anlegen der Serie wird der Anker aus
    /// dem Startdatum abgeleitet"). `nil` für `.tage`, wo kein Anker existiert.
    ///
    /// Eigene Datei statt Erweiterung von `Wiederholungsintervall.swift`: Diese Ableitungsregel ist
    /// P7-Fachlogik (Serienanlage), nicht Teil des von P1a bereits abgeschlossenen, reinen
    /// Kalenderarithmetik-Kerns.
    ///
    /// Total ohne Fehlerfall: `datum.wochentag()`/`datum.tag`/`datum.monat` liegen für einen bereits
    /// validierten `Kalendertag` immer in den von `Terminanker`s validierenden Initialisierern
    /// verlangten Bereichen – `try?` kann hier nie tatsächlich fehlschlagen, ist aber nötig, weil diese
    /// Initialisierer selbst werfend deklariert sind.
    public static func abgeleitet(aus datum: Kalendertag, einheit: Wiederholungseinheit) -> Terminanker? {
        switch einheit {
        case .tage:
            return nil
        case .wochen:
            return try? Terminanker(wochentag: datum.wochentag())
        case .monate:
            return try? Terminanker(tagImMonat: datum.tag)
        case .jahre:
            return try? Terminanker(monat: datum.monat, tag: datum.tag)
        }
    }
}
