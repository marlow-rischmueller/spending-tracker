import Foundation

/// Sortierung für `AusgabeRepository.suchen(...)` (F-20).
public enum AusgabenSortierung: Equatable, Sendable {
    case datumAbsteigend
    case datumAufsteigend
    case betragAbsteigend
    case betragAufsteigend
}
