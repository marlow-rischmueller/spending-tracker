import Foundation

/// Filterkontext für `AusgabeRepository.suchen(...)` (F-20, UC-09).
///
/// Ein einziger Filtertyp für Liste, Kennzahlen und Diagramme ist Voraussetzung für K11/UC-09:
/// „Kennzahlen, Listen, Diagramme und Vergleichswerte einer Ansicht verwenden immer denselben
/// Filterkontext." Enthält bewusst keine Aggregation (Summen, Kategorie-Verteilung) – das ist
/// Fachlogik der jeweiligen Auswertung (P9) auf den zurückgelieferten Ausgaben, nicht Aufgabe des
/// Repositorys.
public struct AusgabenFilter: Equatable, Sendable {
    /// Nur Ausgaben, deren `datum` innerhalb dieses Zeitraums liegt. `nil` bedeutet: kein
    /// Zeitraumfilter.
    public var zeitraum: Kalenderzeitraum?
    public var kategorieID: UUID?
    public var unterkategorieID: UUID?
    public var haendlerID: UUID?
    public var zahlungsquelleID: UUID?
    /// Filtert nach `Herkunft` (manuell/wiederkehrend, F-20 „wiederkehrend/unregelmäßig"). `nil`
    /// bedeutet: beide.
    public var herkunft: Herkunft?
    /// Volltextsuche in Händlername und Notiz (F-20), fallunabhängig. `nil` oder leer bedeutet: kein
    /// Textfilter.
    public var volltext: String?
    /// `false` (Vorgabe): nur aktive Ausgaben, Papierkorb-Einträge sind ausgeblendet. `true`: nur
    /// Papierkorb-Einträge (F-10-Ansicht). Es gibt bewusst keine dritte Option „beides zusammen" –
    /// keiner der bekannten Anwendungsfälle (F-20-Liste, F-10-Papierkorb) braucht sie.
    public var nurPapierkorb: Bool

    public init(
        zeitraum: Kalenderzeitraum? = nil,
        kategorieID: UUID? = nil,
        unterkategorieID: UUID? = nil,
        haendlerID: UUID? = nil,
        zahlungsquelleID: UUID? = nil,
        herkunft: Herkunft? = nil,
        volltext: String? = nil,
        nurPapierkorb: Bool = false
    ) {
        self.zeitraum = zeitraum
        self.kategorieID = kategorieID
        self.unterkategorieID = unterkategorieID
        self.haendlerID = haendlerID
        self.zahlungsquelleID = zahlungsquelleID
        self.herkunft = herkunft
        self.volltext = volltext
        self.nurPapierkorb = nurPapierkorb
    }
}
