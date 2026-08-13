import Foundation

/// Sortierung für `AusgabeRepository.suchen(...)` (F-20).
///
/// Bei Gleichstand im primären Sortierschlüssel (gleiches `datum` bzw. gleicher `betrag`) sortieren
/// alle vier Varianten zusätzlich stabil sekundär **aufsteigend nach `metadaten.id.uuidString`** –
/// unabhängig von der primären Richtung, also auch bei `datumAbsteigend`/`betragAbsteigend`. Jede
/// Implementierung dieses Protokolls (Test-Doppelgänger jetzt, `AusgabenPersistenz` später) muss diese
/// zweite Ordnung anwenden.
///
/// Ohne dieses Kriterium wäre die Reihenfolge gleichrangiger Treffer von der internen
/// Speicherordnung abhängig (z. B. der Iterationsreihenfolge eines Dictionarys oder eines
/// SwiftData-`ModelContext` ohne explizites zweites Sortierkriterium) und könnte zwischen zwei
/// Aufrufen wechseln, obwohl sich der Datenbestand nicht geändert hat. In Kombination mit `limit`
/// (F-17 „jüngste Ausgaben") wäre das besonders sichtbar: Bei mehreren Ausgaben desselben Tages könnte
/// eine auf drei Einträge begrenzte Anzeige bei jedem Aufruf andere Ausgaben zeigen.
public enum AusgabenSortierung: Equatable, Sendable {
    case datumAbsteigend
    case datumAufsteigend
    case betragAbsteigend
    case betragAufsteigend
}
