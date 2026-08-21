import Foundation

/// Die Entscheidung, ab wann Termine einer neu angelegten Serie mit vergangenem Startdatum tatsächlich
/// erzeugt werden (F-16).
public enum NacherzeugungsWahl: Equatable, Sendable {
    /// Nur Termine ab heute – vergangene, bereits verstrichene Termine werden bewusst nie nacherzeugt
    /// (Entscheidung 5 der P7-Akzeptanzmatrix: `erzeugungAb` ist danach unveränderlich).
    case nurAbHeute
    /// Auch bereits vergangene Termine ab dem Startdatum werden erzeugt.
    case vergangeneTermineNacherzeugen
}

/// Legt Serie und erste Version gemeinsam an (F-11, F-16).
///
/// Eng zugeschnitten, kein generisches `inTransaktion {...}` – Begründung wie
/// `ErsteinrichtungAbschluss`/`AusgabeErfassung`/`ImportSchreiber` in `repository-vertraege.md`.
public protocol WiederholungsRegelAnlage: Sendable {
    /// `nacherzeugungsWahl` ist zwingend, sobald `startdatum < heute` (F-16); wird sie in diesem Fall
    /// nicht übergeben, wirft die Operation `WiederholungsRegelAnlageFehler.nacherzeugungswahlErforderlich`,
    /// **bevor** irgendetwas gespeichert wird.
    ///
    /// - Parameter anker: `nil` leitet den Anker aus `startdatum` ab (`Terminanker.abgeleitet(aus:einheit:)`,
    ///   ADR-005 §4.3).
    @discardableResult
    func anlegen(
        name: String?,
        startdatum: Kalendertag,
        intervall: Wiederholungsintervall,
        anker: Terminanker?,
        vorlage: WiederholungsVorlage,
        nacherzeugungsWahl: NacherzeugungsWahl?,
        heute: Kalendertag
    ) async throws -> (serie: WiederholungsSerie, version: WiederholungsRegelVersion)
}

/// Fehler bei `WiederholungsRegelAnlage.anlegen(...)`.
public enum WiederholungsRegelAnlageFehler: Error, Equatable, Sendable {
    case nacherzeugungswahlErforderlich
}

extension WiederholungsRegelAnlageFehler: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .nacherzeugungswahlErforderlich:
            return
                "Bei einem Startdatum in der Vergangenheit muss angegeben werden, ob vergangene Termine nacherzeugt werden sollen."
        }
    }
}

/// Reine Planungslogik für `WiederholungsRegelAnlage.anlegen(...)` – unabhängig von jeder Persistenz,
/// damit sowohl die echte `SwiftDataSpeicher`-Implementierung als auch ein Test-Doppelgänger exakt
/// dasselbe Verhalten zeigen (analog `Aenderungskennungsvergabe`).
public enum WiederholungsRegelAnlagePlanung {
    /// Berechnet `erzeugungAb` (F-16) und den tatsächlich zu verwendenden Anker (ADR-005 §4.3).
    public static func geplant(
        startdatum: Kalendertag,
        intervall: Wiederholungsintervall,
        anker: Terminanker?,
        nacherzeugungsWahl: NacherzeugungsWahl?,
        heute: Kalendertag
    ) throws(WiederholungsRegelAnlageFehler) -> (erzeugungAb: Kalendertag, anker: Terminanker?) {
        if startdatum < heute, nacherzeugungsWahl == nil {
            throw WiederholungsRegelAnlageFehler.nacherzeugungswahlErforderlich
        }
        let erzeugungAb: Kalendertag
        switch nacherzeugungsWahl {
        case .nurAbHeute:
            erzeugungAb = heute
        case .vergangeneTermineNacherzeugen, nil:
            erzeugungAb = startdatum
        }
        let tatsaechlicherAnker = anker ?? Terminanker.abgeleitet(aus: startdatum, einheit: intervall.einheit)
        return (erzeugungAb, tatsaechlicherAnker)
    }
}
