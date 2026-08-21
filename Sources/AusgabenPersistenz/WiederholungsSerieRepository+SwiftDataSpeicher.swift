import AusgabenDomain
import Foundation
import SwiftData

extension SwiftDataSpeicher: WiederholungsSerieRepository {
    /// Nicht `private`: Wird auch von `WiederholungsRegelAnlage+SwiftDataSpeicher.swift` und
    /// `WiederholungsErzeugung+SwiftDataSpeicher.swift` wiederverwendet.
    func zeile(serieID id: UUID) throws -> SDWiederholungsSerie? {
        var deskriptor = FetchDescriptor<SDWiederholungsSerie>(predicate: #Predicate { $0.id == id })
        deskriptor.fetchLimit = 1
        return try context.fetch(deskriptor).first
    }

    public func finden(id: UUID) async throws -> WiederholungsSerie? {
        try zeile(serieID: id).map(domaene)
    }

    @discardableResult
    public func speichern(_ serie: WiederholungsSerie, heute: Kalendertag) async throws -> WiederholungsSerie {
        let bestehendeZeile = try zeile(serieID: serie.metadaten.id)
        let bestehendeMetadaten = try bestehendeZeile.map(leseMetadaten)
        do {
            let neueMetadaten = try metadatenFuerSchreiben(
                id: serie.metadaten.id,
                bestehend: bestehendeMetadaten,
                heute: heute
            )
            let zielZeile = bestehendeZeile ?? neueLeereSerieZeile(id: serie.metadaten.id)
            schreibeFachfelder(zielZeile, serie)
            schreibeMetadaten(zielZeile, neueMetadaten)
            try sichernMitRollback()
            return serie.mitMetadaten(neueMetadaten)
        } catch {
            context.rollback()
            throw error
        }
    }

    /// Nicht `private`: Wird auch von `WiederholungsRegelAnlage+SwiftDataSpeicher.swift`
    /// wiederverwendet, das Serie und erste Version im selben `ModelContext` vorbereitet.
    func neueLeereSerieZeile(id: UUID) -> SDWiederholungsSerie {
        let neue = SDWiederholungsSerie(
            id: id,
            erstelltAm: .distantPast,
            geaendertAm: .distantPast,
            revision: 0,
            geraeteID: UUID(),
            name: nil,
            erzeugungAb: .distantPast,
            beendetAm: nil
        )
        context.insert(neue)
        return neue
    }

    public func alle() async throws -> [WiederholungsSerie] {
        try context.fetch(FetchDescriptor<SDWiederholungsSerie>())
            .sorted { $0.id.uuidString < $1.id.uuidString }
            .map(domaene)
    }
}
