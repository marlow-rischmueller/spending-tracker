import Foundation

/// Schließt die aktuell offene Version einer Serie und legt eine neue offene Version ab einem Stichtag
/// an (F-13, ADR-005 §4.3.1/§4.3.2).
public protocol WiederholungsRegelAenderung: Sendable {
    /// `neuerZeitplan == nil` (Inhaltsänderung, K3): die neue Version übernimmt `intervall`/`anker`
    /// unverändert von der Vorgängerversion. `neuerZeitplan != nil` (Zeitplanänderung): die neue
    /// Version beschreibt den Zeitplan vollständig aus sich heraus, unabhängig von der
    /// Vorgängerkadenz. Die geschlossene Vorgängerversion erhält `wirksamBis = stichtag.plus(tage: -1)`.
    @discardableResult
    func aendern(
        serieID: UUID,
        stichtag: Kalendertag,
        neueVorlage: WiederholungsVorlage,
        neuerZeitplan: (intervall: Wiederholungsintervall, anker: Terminanker?)?,
        heute: Kalendertag
    ) async throws -> (geschlossen: WiederholungsRegelVersion, neu: WiederholungsRegelVersion)
}

/// Fehler bei `WiederholungsRegelAenderung.aendern(...)`.
public enum WiederholungsRegelAenderungFehler: Error, Equatable, Sendable {
    case stichtagNichtNachVersionsbeginn
    /// Vertragsfehler: Es existiert keine Serie mit dieser ID oder keine aktuell offene Version dafür.
    case serieOderOffeneVersionNichtGefunden
}

extension WiederholungsRegelAenderungFehler: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .stichtagNichtNachVersionsbeginn:
            return "Der Stichtag einer Regeländerung muss nach dem Beginn der aktuell gültigen Version liegen."
        case .serieOderOffeneVersionNichtGefunden:
            return "Diese Serie oder ihre aktuell gültige Version wurde nicht gefunden."
        }
    }
}

/// Reine Planungslogik für `WiederholungsRegelAenderung.aendern(...)` – siehe
/// `WiederholungsRegelAnlagePlanung` zur Begründung.
public enum WiederholungsRegelAenderungPlanung {
    /// Berechnet das Ende der geschlossenen Version sowie Intervall/Anker der neuen Version.
    public static func geplant(
        offeneVersion: WiederholungsRegelVersion,
        stichtag: Kalendertag,
        neuerZeitplan: (intervall: Wiederholungsintervall, anker: Terminanker?)?
    ) throws(WiederholungsRegelAenderungFehler) -> (
        geschlosseneWirksamBis: Kalendertag, neueIntervall: Wiederholungsintervall, neuerAnker: Terminanker?
    ) {
        guard stichtag > offeneVersion.wirksamAb else {
            throw WiederholungsRegelAenderungFehler.stichtagNichtNachVersionsbeginn
        }
        let geschlosseneWirksamBis = stichtag.plus(tage: -1)
        let neueIntervall: Wiederholungsintervall
        let neuerAnker: Terminanker?
        if let neuerZeitplan {
            neueIntervall = neuerZeitplan.intervall
            neuerAnker = neuerZeitplan.anker
        } else {
            neueIntervall = offeneVersion.intervall
            neuerAnker = offeneVersion.anker
        }
        return (geschlosseneWirksamBis, neueIntervall, neuerAnker)
    }
}
