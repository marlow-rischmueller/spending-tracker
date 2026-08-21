import AusgabenDomain
import Foundation
import SwiftData

extension SwiftDataSpeicher: WiederholungsRegelVersionRepository {
    /// Nicht `private`: Wird auch von `WiederholungsRegelAnlage+SwiftDataSpeicher.swift`,
    /// `WiederholungsRegelAenderung+SwiftDataSpeicher.swift` und
    /// `WiederholungsErzeugung+SwiftDataSpeicher.swift` wiederverwendet.
    func zeile(regelVersionID id: UUID) throws -> SDWiederholungsRegelVersion? {
        var deskriptor = FetchDescriptor<SDWiederholungsRegelVersion>(predicate: #Predicate { $0.id == id })
        deskriptor.fetchLimit = 1
        return try context.fetch(deskriptor).first
    }

    public func finden(id: UUID) async throws -> WiederholungsRegelVersion? {
        try zeile(regelVersionID: id).map(domaene)
    }

    @discardableResult
    public func speichern(
        _ version: WiederholungsRegelVersion,
        heute: Kalendertag
    ) async throws -> WiederholungsRegelVersion {
        let bestehendeZeile = try zeile(regelVersionID: version.metadaten.id)
        let bestehendeMetadaten = try bestehendeZeile.map(leseMetadaten)
        do {
            let neueMetadaten = try metadatenFuerSchreiben(
                id: version.metadaten.id,
                bestehend: bestehendeMetadaten,
                heute: heute
            )
            let zielZeile = bestehendeZeile ?? neueLeereRegelVersionZeile(id: version.metadaten.id)
            schreibeFachfelder(zielZeile, version)
            schreibeMetadaten(zielZeile, neueMetadaten)
            try sichernMitRollback()
            return version.mitMetadaten(neueMetadaten)
        } catch {
            context.rollback()
            throw error
        }
    }

    /// Nicht `private`: Wird auch von `WiederholungsRegelAnlage+SwiftDataSpeicher.swift` und
    /// `WiederholungsRegelAenderung+SwiftDataSpeicher.swift` wiederverwendet.
    func neueLeereRegelVersionZeile(id: UUID) -> SDWiederholungsRegelVersion {
        let neue = SDWiederholungsRegelVersion(
            id: id,
            erstelltAm: .distantPast,
            geaendertAm: .distantPast,
            revision: 0,
            geraeteID: UUID(),
            serieID: UUID(),
            wirksamAb: .distantPast,
            wirksamBis: nil,
            intervallEinheit: "tage",
            intervallVielfaches: 1,
            ankerTyp: nil,
            ankerWochentag: nil,
            ankerTagImMonat: nil,
            ankerMonat: nil,
            vorlageBetragCent: 0,
            vorlageWaehrungscode: Geldbetrag.waehrung,
            vorlageKategorieID: UUID(),
            vorlageUnterkategorieID: nil,
            vorlageHaendlerID: nil,
            vorlageZahlungsquelleID: nil,
            vorlageNotiz: nil
        )
        context.insert(neue)
        return neue
    }

    public func versionen(serieID: UUID) async throws -> [WiederholungsRegelVersion] {
        try context.fetch(FetchDescriptor<SDWiederholungsRegelVersion>(predicate: #Predicate { $0.serieID == serieID }))
            .sorted { $0.wirksamAb < $1.wirksamAb }
            .map(domaene)
    }
}
