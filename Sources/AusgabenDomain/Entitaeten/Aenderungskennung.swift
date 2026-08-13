import Foundation

/// Die Änderungskennung einer Entität aus logischer Revision und der Installation, die diese
/// Revision geschrieben hat (ADR-009, Abschnitt 4.2).
///
/// Reiner Wertetyp: Dieses Paket modelliert nur die Form der Kennung. Die Vergabelogik
/// (`neueRevision = max(lokalerZaehler, revision) + 1` bei einer lokalen fachlichen Änderung, reines
/// Anheben des Zählers beim Empfang einer fremden Fassung) ist laut ADR-009 „eine Zusicherung der
/// Repository-Schicht, nicht des Aufrufers" und gehört dorthin, sobald diese Schicht entsteht.
public struct Aenderungskennung: Equatable, Hashable, Sendable, Codable {
    /// Die logische Revision (Lamport-Zähler der erzeugenden Installation).
    public let revision: Int64
    /// Die Installation, die diese Revision geschrieben hat.
    public let geraeteID: UUID

    public init(revision: Int64, geraeteID: UUID) {
        self.revision = revision
        self.geraeteID = geraeteID
    }
}
