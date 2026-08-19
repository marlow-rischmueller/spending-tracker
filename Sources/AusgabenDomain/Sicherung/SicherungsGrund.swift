import Foundation

/// Der Anlass einer Sicherung (ADR-007 §4.3/§4.4).
public enum SicherungsGrund: String, Equatable, Sendable, Codable {
    /// Ausdrücklich über „Jetzt sichern" ausgelöst.
    case manuell
    /// Zwingend vor einem Import erzeugt (Invariante 2/3) – immer angeheftet (Invariante 12).
    case vorImport
}
