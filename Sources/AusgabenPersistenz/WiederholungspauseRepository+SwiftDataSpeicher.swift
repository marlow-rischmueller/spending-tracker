import AusgabenDomain
import Foundation
import SwiftData

extension SwiftDataSpeicher: WiederholungspauseRepository {
    /// Nicht `private`: Wird auch von `WiederholungsErzeugung+SwiftDataSpeicher.swift` wiederverwendet.
    func zeile(pauseID id: UUID) throws -> SDWiederholungspause? {
        var deskriptor = FetchDescriptor<SDWiederholungspause>(predicate: #Predicate { $0.id == id })
        deskriptor.fetchLimit = 1
        return try context.fetch(deskriptor).first
    }

    public func finden(id: UUID) async throws -> Wiederholungspause? {
        try zeile(pauseID: id).map(domaene)
    }

    @discardableResult
    public func speichern(_ pause: Wiederholungspause, heute: Kalendertag) async throws -> Wiederholungspause {
        let bestehendeZeile = try zeile(pauseID: pause.metadaten.id)
        let bestehendeMetadaten = try bestehendeZeile.map(leseMetadaten)
        do {
            let neueMetadaten = try metadatenFuerSchreiben(
                id: pause.metadaten.id,
                bestehend: bestehendeMetadaten,
                heute: heute
            )
            let zielZeile = bestehendeZeile ?? neueLeerePauseZeile(id: pause.metadaten.id)
            schreibeFachfelder(zielZeile, pause)
            schreibeMetadaten(zielZeile, neueMetadaten)
            try sichernMitRollback()
            return pause.mitMetadaten(neueMetadaten)
        } catch {
            context.rollback()
            throw error
        }
    }

    /// Nicht `private`: Wird auch von `WiederholungsErzeugung+SwiftDataSpeicher.swift` wiederverwendet.
    func neueLeerePauseZeile(id: UUID) -> SDWiederholungspause {
        let neue = SDWiederholungspause(
            id: id,
            erstelltAm: .distantPast,
            geaendertAm: .distantPast,
            revision: 0,
            geraeteID: UUID(),
            serieID: UUID(),
            von: .distantPast,
            bis: nil
        )
        context.insert(neue)
        return neue
    }

    public func pausen(serieID: UUID) async throws -> [Wiederholungspause] {
        try context.fetch(FetchDescriptor<SDWiederholungspause>(predicate: #Predicate { $0.serieID == serieID }))
            .sorted { $0.von < $1.von }
            .map(domaene)
    }
}
