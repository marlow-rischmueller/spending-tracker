import AusgabenDomain
import Foundation
import SwiftData

extension SwiftDataSpeicher: UnterkategorieRepository {
    /// Nicht `private`: Wird auch von `ImportSchreiber+SwiftDataSpeicher.swift` wiederverwendet
    /// (find-or-create beim Zusammenführen-Import, P6).
    func zeile(unterkategorieID id: UUID) throws -> SDUnterkategorie? {
        var deskriptor = FetchDescriptor<SDUnterkategorie>(predicate: #Predicate { $0.id == id })
        deskriptor.fetchLimit = 1
        return try context.fetch(deskriptor).first
    }

    public func finden(id: UUID) async throws -> Unterkategorie? {
        try zeile(unterkategorieID: id).map(domaene)
    }

    @discardableResult
    public func speichern(_ unterkategorie: Unterkategorie, heute: Kalendertag) async throws -> Unterkategorie {
        let bestehendeZeile = try zeile(unterkategorieID: unterkategorie.metadaten.id)

        // Namenseindeutigkeit innerhalb derselben Elternkategorie (Kapitel 5) wird vor jeder
        // Kontextmutation geprüft, damit ein Verstoß den Installationszustand nicht berührt.
        let elternKategorieID = unterkategorie.elternKategorieID
        let eigeneID = unterkategorie.metadaten.id
        let geschwister = try context.fetch(
            FetchDescriptor<SDUnterkategorie>(
                predicate: #Predicate { $0.elternKategorieID == elternKategorieID && $0.id != eigeneID }
            )
        )
        let dupliziert = geschwister.contains {
            $0.name.caseInsensitiveCompare(unterkategorie.name) == .orderedSame
        }
        guard !dupliziert else { throw UnterkategorieSpeichernFehler.nameBereitsVergeben }

        let bestehendeMetadaten = try bestehendeZeile.map(leseMetadaten)
        do {
            let neueMetadaten = try metadatenFuerSchreiben(
                id: unterkategorie.metadaten.id,
                bestehend: bestehendeMetadaten,
                heute: heute
            )
            let zielZeile = bestehendeZeile ?? neueLeereUnterkategorieZeile(id: unterkategorie.metadaten.id)
            schreibeFachfelder(zielZeile, unterkategorie)
            schreibeMetadaten(zielZeile, neueMetadaten)
            try sichernMitRollback()
            return unterkategorie.mitMetadaten(neueMetadaten)
        } catch {
            context.rollback()
            throw error
        }
    }

    /// Nicht `private`: Wird auch von `ImportSchreiber+SwiftDataSpeicher.swift` wiederverwendet.
    func neueLeereUnterkategorieZeile(id: UUID) -> SDUnterkategorie {
        let neue = SDUnterkategorie(
            id: id,
            erstelltAm: .distantPast,
            geaendertAm: .distantPast,
            revision: 0,
            geraeteID: UUID(),
            elternKategorieID: UUID(),
            name: "",
            symbol: nil,
            farbe: nil,
            sortierung: 0,
            archiviert: false
        )
        context.insert(neue)
        return neue
    }

    public func fuerKategorie(_ kategorieID: UUID, einschliesslichArchivierter: Bool) async throws -> [Unterkategorie] {
        let zeilen = try context.fetch(
            FetchDescriptor<SDUnterkategorie>(predicate: #Predicate { $0.elternKategorieID == kategorieID })
        )
        return
            try zeilen
            .filter { einschliesslichArchivierter || !$0.archiviert }
            .sorted {
                $0.sortierung != $1.sortierung ? $0.sortierung < $1.sortierung : $0.id.uuidString < $1.id.uuidString
            }
            .map(domaene)
    }

    public func loeschen(unterkategorieID: UUID) async throws {
        guard let zielZeile = try zeile(unterkategorieID: unterkategorieID) else { return }
        let referenziert = try zeileExistiert(
            FetchDescriptor<SDAusgabe>(predicate: #Predicate { $0.unterkategorieID == unterkategorieID })
        )
        guard !referenziert else { throw StammdatenLoeschFehler.nochReferenziert }
        context.delete(zielZeile)
        try sichernMitRollback()
    }
}
