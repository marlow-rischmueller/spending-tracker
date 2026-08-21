import Foundation

/// Der inhaltliche Bauplan einer wiederkehrenden Ausgabe – exakt die Felder aus F-13 „Kategorie,
/// optionale Unterkategorie, Händler, Zahlungsquelle, Notiz und Standardbetrag".
///
/// Reiner Wertetyp ohne `EntitaetsMetadaten`: Eine Vorlage existiert nie eigenständig, sondern immer
/// als Teil genau einer `WiederholungsRegelVersion`, die selbst die Metadaten trägt.
public struct WiederholungsVorlage: Equatable, Hashable, Sendable {
    public let betrag: Geldbetrag
    public let kategorieID: UUID
    public let unterkategorieID: UUID?
    public let haendlerID: UUID?
    public let zahlungsquelleID: UUID?
    public let notiz: String?

    public init(
        betrag: Geldbetrag,
        kategorieID: UUID,
        unterkategorieID: UUID? = nil,
        haendlerID: UUID? = nil,
        zahlungsquelleID: UUID? = nil,
        notiz: String? = nil
    ) {
        self.betrag = betrag
        self.kategorieID = kategorieID
        self.unterkategorieID = unterkategorieID
        self.haendlerID = haendlerID
        self.zahlungsquelleID = zahlungsquelleID
        self.notiz = notiz
    }
}

extension WiederholungsVorlage: Codable {}
