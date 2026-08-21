import AusgabenDomain
import Foundation
import SwiftData

extension SwiftDataSpeicher: WiederholungsVorkommnisRepository {
    /// Nicht `private`: Wird auch von `WiederholungsAusnahmeBearbeitung+SwiftDataSpeicher.swift` und
    /// `WiederholungsErzeugung+SwiftDataSpeicher.swift` wiederverwendet.
    func zeile(vorkommnisID id: UUID) throws -> SDWiederholungsVorkommnis? {
        var deskriptor = FetchDescriptor<SDWiederholungsVorkommnis>(predicate: #Predicate { $0.id == id })
        deskriptor.fetchLimit = 1
        return try context.fetch(deskriptor).first
    }

    public func finden(id: UUID) async throws -> WiederholungsVorkommnis? {
        try zeile(vorkommnisID: id).map(domaene)
    }

    @discardableResult
    public func speichern(
        _ vorkommnis: WiederholungsVorkommnis,
        heute: Kalendertag
    ) async throws -> WiederholungsVorkommnis {
        let bestehendeZeile = try zeile(vorkommnisID: vorkommnis.metadaten.id)

        // K1-Eindeutigkeit `(serieID, faelligkeitsdatum)` wird nur bei Neuanlage geprüft (Invariante
        // 1) – vor jeder Kontextmutation, damit ein Verstoß den Installationszustand nicht berührt.
        if bestehendeZeile == nil {
            let serieID = vorkommnis.serieID
            let datum = vorkommnis.faelligkeitsdatum.alsUTCDatum()
            let konflikt = try zeileExistiert(
                FetchDescriptor<SDWiederholungsVorkommnis>(
                    predicate: #Predicate { $0.serieID == serieID && $0.faelligkeitsdatum == datum }
                )
            )
            guard !konflikt else { throw WiederholungsVorkommnisFehler.terminBereitsVorhanden }
        }

        let bestehendeMetadaten = try bestehendeZeile.map(leseMetadaten)
        do {
            let neueMetadaten = try metadatenFuerSchreiben(
                id: vorkommnis.metadaten.id,
                bestehend: bestehendeMetadaten,
                heute: heute
            )
            let zielZeile = bestehendeZeile ?? neueLeereVorkommnisZeile(id: vorkommnis.metadaten.id)
            schreibeFachfelder(zielZeile, vorkommnis)
            schreibeMetadaten(zielZeile, neueMetadaten)
            try sichernMitRollback()
            return vorkommnis.mitMetadaten(neueMetadaten)
        } catch {
            context.rollback()
            throw error
        }
    }

    /// Nicht `private`: Wird auch von `WiederholungsErzeugung+SwiftDataSpeicher.swift` wiederverwendet,
    /// das mehrere Vorkommnis-Zeilen im selben `ModelContext` vorbereitet.
    func neueLeereVorkommnisZeile(id: UUID) -> SDWiederholungsVorkommnis {
        let neue = SDWiederholungsVorkommnis(
            id: id,
            erstelltAm: .distantPast,
            geaendertAm: .distantPast,
            revision: 0,
            geraeteID: UUID(),
            serieID: UUID(),
            faelligkeitsdatum: .distantPast,
            status: "erzeugt",
            erzeugendeVersionID: UUID(),
            ausgabeID: nil,
            istAusnahme: false
        )
        context.insert(neue)
        return neue
    }

    public func vorkommnisse(serieID: UUID) async throws -> [WiederholungsVorkommnis] {
        try context.fetch(
            FetchDescriptor<SDWiederholungsVorkommnis>(predicate: #Predicate { $0.serieID == serieID })
        )
        .sorted { $0.faelligkeitsdatum < $1.faelligkeitsdatum }
        .map(domaene)
    }

    public func vorkommnis(ausgabeID: UUID) async throws -> WiederholungsVorkommnis? {
        var deskriptor = FetchDescriptor<SDWiederholungsVorkommnis>(predicate: #Predicate { $0.ausgabeID == ausgabeID })
        deskriptor.fetchLimit = 1
        return try context.fetch(deskriptor).first.map(domaene)
    }
}
