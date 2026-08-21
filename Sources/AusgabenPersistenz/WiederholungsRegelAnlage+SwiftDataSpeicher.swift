import AusgabenDomain
import Foundation
import SwiftData

/// SwiftData-Umsetzung von `WiederholungsRegelAnlage`.
///
/// Die eigentliche Planungsentscheidung (`erzeugungAb`, tatsächlicher Anker) liegt in der reinen,
/// persistenzfreien `WiederholungsRegelAnlagePlanung` – dieselbe Logik, die auch ein Test-Fake gegen
/// die Ebene-1-Vertragstests verwendet (analog `Aenderungskennungsvergabe`). Bereitet Serie- und
/// Versions-Zeile im selben `ModelContext` vor, bevor **ein einziges** `sichernMitRollback()` beide
/// gemeinsam speichert (Invariante 12) – dasselbe Muster wie `ErsteinrichtungAbschluss`/
/// `AusgabeErfassung`.
extension SwiftDataSpeicher: WiederholungsRegelAnlage {
    @discardableResult
    public func anlegen(
        name: String?,
        startdatum: Kalendertag,
        intervall: Wiederholungsintervall,
        anker: Terminanker?,
        vorlage: WiederholungsVorlage,
        nacherzeugungsWahl: NacherzeugungsWahl?,
        heute: Kalendertag
    ) async throws -> (serie: WiederholungsSerie, version: WiederholungsRegelVersion) {
        let geplant = try WiederholungsRegelAnlagePlanung.geplant(
            startdatum: startdatum,
            intervall: intervall,
            anker: anker,
            nacherzeugungsWahl: nacherzeugungsWahl,
            heute: heute
        )

        let serieMetadatenPlatzhalter = EntitaetsMetadaten.neuAngelegt(heute: heute)
        let neueSerie = WiederholungsSerie(
            metadaten: serieMetadatenPlatzhalter,
            name: name,
            erzeugungAb: geplant.erzeugungAb,
            beendetAm: nil
        )
        let versionMetadatenPlatzhalter = EntitaetsMetadaten.neuAngelegt(heute: heute)
        let neueVersion = try WiederholungsRegelVersion(
            metadaten: versionMetadatenPlatzhalter,
            serieID: serieMetadatenPlatzhalter.id,
            wirksamAb: startdatum,
            wirksamBis: nil,
            intervall: intervall,
            anker: geplant.anker,
            vorlage: vorlage
        )

        do {
            let serieMetadaten = try metadatenFuerSchreiben(
                id: neueSerie.metadaten.id,
                bestehend: nil,
                heute: heute
            )
            let serieZeile = neueLeereSerieZeile(id: neueSerie.metadaten.id)
            schreibeFachfelder(serieZeile, neueSerie)
            schreibeMetadaten(serieZeile, serieMetadaten)

            let versionMetadaten = try metadatenFuerSchreiben(
                id: neueVersion.metadaten.id,
                bestehend: nil,
                heute: heute
            )
            let versionZeile = neueLeereRegelVersionZeile(id: neueVersion.metadaten.id)
            schreibeFachfelder(versionZeile, neueVersion)
            schreibeMetadaten(versionZeile, versionMetadaten)

            try sichernMitRollback()
            return (neueSerie.mitMetadaten(serieMetadaten), neueVersion.mitMetadaten(versionMetadaten))
        } catch {
            context.rollback()
            throw error
        }
    }
}
