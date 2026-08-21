import AusgabenDomain
import Foundation
import SwiftData

/// SwiftData-Umsetzung von `WiederholungsRegelAenderung`.
///
/// Die Planungsentscheidung (Ende der geschlossenen Version, Intervall/Anker der neuen Version) liegt
/// in der reinen `WiederholungsRegelAenderungPlanung` (siehe `WiederholungsRegelAnlage+SwiftDataSpeicher`
/// zur Begründung). Schließen der alten und Anlage der neuen Version liegen in **einem**
/// `sichernMitRollback()` (Invariante 12).
extension SwiftDataSpeicher: WiederholungsRegelAenderung {
    @discardableResult
    public func aendern(
        serieID: UUID,
        stichtag: Kalendertag,
        neueVorlage: WiederholungsVorlage,
        neuerZeitplan: (intervall: Wiederholungsintervall, anker: Terminanker?)?,
        heute: Kalendertag
    ) async throws -> (geschlossen: WiederholungsRegelVersion, neu: WiederholungsRegelVersion) {
        let offeneZeile = try offeneVersionZeile(serieID: serieID)
        guard let offeneZeile else {
            throw WiederholungsRegelAenderungFehler.serieOderOffeneVersionNichtGefunden
        }
        let offeneVersion = try domaene(offeneZeile)

        let geplant = try WiederholungsRegelAenderungPlanung.geplant(
            offeneVersion: offeneVersion,
            stichtag: stichtag,
            neuerZeitplan: neuerZeitplan
        )

        let geschlosseneVersion = try WiederholungsRegelVersion(
            metadaten: offeneVersion.metadaten,
            serieID: offeneVersion.serieID,
            wirksamAb: offeneVersion.wirksamAb,
            wirksamBis: geplant.geschlosseneWirksamBis,
            intervall: offeneVersion.intervall,
            anker: offeneVersion.anker,
            vorlage: offeneVersion.vorlage
        )
        let neuePlatzhalterMetadaten = EntitaetsMetadaten.neuAngelegt(heute: heute)
        let neueVersion = try WiederholungsRegelVersion(
            metadaten: neuePlatzhalterMetadaten,
            serieID: serieID,
            wirksamAb: stichtag,
            wirksamBis: nil,
            intervall: geplant.neueIntervall,
            anker: geplant.neuerAnker,
            vorlage: neueVorlage
        )

        do {
            let geschlosseneMetadaten = try metadatenFuerSchreiben(
                id: offeneVersion.metadaten.id,
                bestehend: offeneVersion.metadaten,
                heute: heute
            )
            schreibeFachfelder(offeneZeile, geschlosseneVersion)
            schreibeMetadaten(offeneZeile, geschlosseneMetadaten)

            let neueMetadaten = try metadatenFuerSchreiben(
                id: neueVersion.metadaten.id,
                bestehend: nil,
                heute: heute
            )
            let neueZeile = neueLeereRegelVersionZeile(id: neueVersion.metadaten.id)
            schreibeFachfelder(neueZeile, neueVersion)
            schreibeMetadaten(neueZeile, neueMetadaten)

            try sichernMitRollback()
            return (geschlosseneVersion.mitMetadaten(geschlosseneMetadaten), neueVersion.mitMetadaten(neueMetadaten))
        } catch {
            context.rollback()
            throw error
        }
    }

    private func offeneVersionZeile(serieID: UUID) throws -> SDWiederholungsRegelVersion? {
        var deskriptor = FetchDescriptor<SDWiederholungsRegelVersion>(
            predicate: #Predicate { $0.serieID == serieID && $0.wirksamBis == nil }
        )
        deskriptor.fetchLimit = 1
        return try context.fetch(deskriptor).first
    }
}
