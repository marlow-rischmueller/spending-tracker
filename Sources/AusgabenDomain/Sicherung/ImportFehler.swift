import Foundation

/// Ein Feld einer `Ausgabe`, das auf eine fehlende Referenz zeigt (`ImportFehler.haengendeReferenzen`).
public enum HaengendesReferenzFeld: Equatable, Sendable {
    case kategorie
    case unterkategorie
    case haendler
    case zahlungsquelle
}

/// Eine einzelne hängende Referenz: `ausgabeID` verweist über `feld` auf `fehlendeID`, die im
/// geprüften Bestand nicht existiert.
public struct HaengendeReferenz: Equatable, Sendable {
    public let ausgabeID: UUID
    public let feld: HaengendesReferenzFeld
    public let fehlendeID: UUID

    public init(ausgabeID: UUID, feld: HaengendesReferenzFeld, fehlendeID: UUID) {
        self.ausgabeID = ausgabeID
        self.feld = feld
        self.fehlendeID = fehlendeID
    }
}

/// Eine Ausgabe, deren `unterkategorieID` zwar existiert, aber zu einer anderen Kategorie gehört als
/// die `kategorieID` derselben Ausgabe.
public struct UnterkategorieKategorieMismatch: Equatable, Sendable {
    public let ausgabeID: UUID
    public let unterkategorieID: UUID
    public let erwarteteKategorieID: UUID
    public let tatsaechlicheElternKategorieID: UUID

    public init(
        ausgabeID: UUID,
        unterkategorieID: UUID,
        erwarteteKategorieID: UUID,
        tatsaechlicheElternKategorieID: UUID
    ) {
        self.ausgabeID = ausgabeID
        self.unterkategorieID = unterkategorieID
        self.erwarteteKategorieID = erwarteteKategorieID
        self.tatsaechlicheElternKategorieID = tatsaechlicheElternKategorieID
    }
}

/// Ein Händler, dessen `standardKategorieID` im geprüften Bestand auf keine vorhandene Kategorie
/// zeigt (P9.1, E-1).
///
/// Eigener Typ statt einer Wiederverwendung von `HaengendeReferenz`: Dort ist `ausgabeID` das
/// tragende Feld, und eine Händlerreferenz ist keine Ausgabenreferenz. Ein künstliches Umdeuten des
/// Feldes würde die Fehlermeldung unverständlich machen.
public struct HaendlerStandardkategorieHaenger: Equatable, Sendable {
    public let haendlerID: UUID
    public let anzeigename: String
    public let fehlendeKategorieID: UUID

    public init(haendlerID: UUID, anzeigename: String, fehlendeKategorieID: UUID) {
        self.haendlerID = haendlerID
        self.anzeigename = anzeigename
        self.fehlendeKategorieID = fehlendeKategorieID
    }
}

/// Fehler rund um den JSON-Import (P6, ADR-007, ADR-009).
public enum ImportFehler: Error, Equatable, Sendable {
    /// Die Formatversion der Datei ist neuer als die von dieser App unterstützte
    /// (`SicherungsDatei.aktuelleFormatVersion`). Vollständige Ablehnung vor jeder anderen
    /// Verarbeitung (Invariante 10).
    case formatVersionUnbekannt(gefunden: Int, unterstuetzt: Int)
    /// Mindestens eine der sechs Listen der Datei enthält dieselbe ID mehrfach (`ausgaben` und
    /// `ausgabenGrabsteine` gemeinsam geprüft, da sie sich denselben ID-Raum teilen). Vollständige
    /// Ablehnung vor jeder anderen Verarbeitung (`EindeutigkeitsValidierung`, Opus-Review-Befund B-1) –
    /// ohne diese Prüfung würde eine doppelte ID die Import-Verarbeitung zum Absturz bringen statt sie
    /// mit einer deutschen Meldung abzulehnen.
    case doppelteIDs([UUID])
    /// Mindestens eine Ausgabe referenziert eine Kategorie, Unterkategorie, einen Händler oder eine
    /// Zahlungsquelle, die im geprüften Bestand nicht existiert (Invariante 11).
    case haengendeReferenzen([HaengendeReferenz])
    /// Mindestens eine Ausgabe referenziert eine vorhandene, aber fachlich falsch zugeordnete
    /// Unterkategorie (Invariante 11).
    case unterkategorieGehoertNichtZurKategorie([UnterkategorieKategorieMismatch])
    /// Mindestens eine Unterkategorie im geprüften Bestand referenziert keine vorhandene
    /// Elternkategorie – unabhängig davon, ob eine Ausgabe sie referenziert (Invariante 11).
    case unterkategorieOhneKategorie([UUID])
    /// Mindestens ein Händler im geprüften Bestand führt eine `standardKategorieID`, zu der keine
    /// Kategorie existiert (P9.1, E-1). `nil` ist zulässig und kein Fehler.
    ///
    /// Nötig, weil `ImportSchreiber` die Händlerzeilen bewusst direkt schreibt und dabei die
    /// Validierung aus `HaendlerRepository.speichern(...)` nicht durchläuft – ohne diese Prüfung wäre
    /// der Import der einzige Weg, eine hängende Standardkategorie in den Bestand zu bringen. Eine so
    /// entstandene Zeile ließe sich anschließend nicht mehr speichern (die Repository-Prüfung lehnt sie
    /// ab), der Händler wäre faktisch unbearbeitbar.
    case haendlerOhneStandardkategorie([HaendlerStandardkategorieHaenger])
    /// `schreibplanFuerZusammenfuehren(...)` wurde aufgerufen, ohne dass für jeden Konflikt der
    /// zuletzt berechneten Wirkungsübersicht eine Entscheidung vorliegt (Invariante 3).
    case entscheidungenUnvollstaendig
}

extension ImportFehler: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .formatVersionUnbekannt(let gefunden, let unterstuetzt):
            return
                "Diese Sicherungsdatei wurde mit einer neueren App-Version erstellt (Formatversion \(gefunden), unterstützt wird bis \(unterstuetzt)). Der Import wurde nicht durchgeführt. Bitte aktualisieren Sie die App."
        case .doppelteIDs:
            return
                "Die Datei enthält mehrfach dieselbe ID für unterschiedliche Datensätze. Der Import wurde nicht durchgeführt. Bitte prüfen Sie, ob die Datei beschädigt ist."
        case .haengendeReferenzen:
            return
                "Die Datei verweist auf fehlende Kategorien, Händler oder Zahlungsquellen. Der Import wurde nicht durchgeführt. Bitte prüfen Sie, ob die Datei vollständig ist."
        case .unterkategorieGehoertNichtZurKategorie:
            return
                "Die Datei enthält eine Ausgabe, deren Unterkategorie zu einer anderen Kategorie gehört. Der Import wurde nicht durchgeführt. Bitte prüfen Sie die Datei auf Unstimmigkeiten."
        case .unterkategorieOhneKategorie:
            return
                "Die Datei enthält eine Unterkategorie ohne zugehörige Kategorie. Der Import wurde nicht durchgeführt. Bitte prüfen Sie die Datei auf Unstimmigkeiten."
        case .haendlerOhneStandardkategorie(let haenger):
            let namen = haenger.map { $0.anzeigename }.joined(separator: ", ")
            return
                "Die Standardkategorie folgender Händler fehlt in der Datei: \(namen). Der Import wurde nicht durchgeführt. Bitte prüfen Sie, ob die Datei vollständig ist."
        case .entscheidungenUnvollstaendig:
            return "Es liegt noch nicht für jeden Konflikt eine Entscheidung vor."
        }
    }
}
