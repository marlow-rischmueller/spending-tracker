import AusgabenDomain
import Foundation
import SwiftData

extension SwiftDataSpeicher: ZahlungsquelleRepository {
    /// Nicht `private`: Wird auch von `ImportSchreiber+SwiftDataSpeicher.swift` wiederverwendet
    /// (find-or-create beim Zusammenführen-Import, P6).
    func zeile(zahlungsquelleID id: UUID) throws -> SDZahlungsquelle? {
        var deskriptor = FetchDescriptor<SDZahlungsquelle>(predicate: #Predicate { $0.id == id })
        deskriptor.fetchLimit = 1
        return try context.fetch(deskriptor).first
    }

    public func finden(id: UUID) async throws -> Zahlungsquelle? {
        try zeile(zahlungsquelleID: id).map(domaene)
    }

    @discardableResult
    public func speichern(_ zahlungsquelle: Zahlungsquelle, heute: Kalendertag) async throws -> Zahlungsquelle {
        let bestehendeZeile = try zeile(zahlungsquelleID: zahlungsquelle.metadaten.id)
        let bestehendeMetadaten = try bestehendeZeile.map(leseMetadaten)
        do {
            let neueMetadaten = try metadatenFuerSchreiben(
                id: zahlungsquelle.metadaten.id,
                bestehend: bestehendeMetadaten,
                heute: heute
            )
            let zielZeile = bestehendeZeile ?? neueLeereZahlungsquelleZeile(id: zahlungsquelle.metadaten.id)
            schreibeFachfelder(zielZeile, zahlungsquelle)
            schreibeMetadaten(zielZeile, neueMetadaten)
            try sichernMitRollback()
            return zahlungsquelle.mitMetadaten(neueMetadaten)
        } catch {
            context.rollback()
            throw error
        }
    }

    /// Nicht `private`: Wird auch von `ErsteinrichtungAbschluss+SwiftDataSpeicher.swift`
    /// wiederverwendet, siehe Dokumentation von `neueLeereZeile(id:)` in `SwiftDataSpeicher.swift`.
    func neueLeereZahlungsquelleZeile(id: UUID) -> SDZahlungsquelle {
        let neue = SDZahlungsquelle(
            id: id,
            erstelltAm: .distantPast,
            geaendertAm: .distantPast,
            revision: 0,
            geraeteID: UUID(),
            name: "",
            symbol: nil,
            sortierung: 0,
            istStandard: false,
            archiviert: false
        )
        context.insert(neue)
        return neue
    }

    public func alle(einschliesslichArchivierter: Bool) async throws -> [Zahlungsquelle] {
        let alleZeilen = try context.fetch(FetchDescriptor<SDZahlungsquelle>())
        return
            try alleZeilen
            .filter { einschliesslichArchivierter || !$0.archiviert }
            .sorted {
                $0.sortierung != $1.sortierung ? $0.sortierung < $1.sortierung : $0.id.uuidString < $1.id.uuidString
            }
            .map(domaene)
    }

    public func loeschen(zahlungsquelleID: UUID) async throws {
        guard let zielZeile = try zeile(zahlungsquelleID: zahlungsquelleID) else { return }
        let referenziert = try zeileExistiert(
            FetchDescriptor<SDAusgabe>(predicate: #Predicate { $0.zahlungsquelleID == zahlungsquelleID })
        )
        guard !referenziert else { throw StammdatenLoeschFehler.nochReferenziert }
        context.delete(zielZeile)
        try sichernMitRollback()
    }
}
